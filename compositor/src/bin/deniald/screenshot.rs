use std::collections::VecDeque;
use std::error::Error;
use std::ffi::OsString;
use std::fs::{self, File, OpenOptions};
use std::io::{self, BufWriter, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Condvar, Mutex};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use denial_core::topology::{AtlasPlan, OutputId};
use smithay::backend::allocator::Modifier;
use smithay::backend::allocator::gbm::GbmAllocator;
use smithay::backend::drm::DrmDeviceFd;
use smithay::backend::renderer::gles::GlesRenderer;
use smithay::utils::{Physical, Rectangle, Size};
use tracing::{info, warn};

use super::clipboard::ClipboardManager;
use super::flutter_runtime::FlutterRuntime;
use super::flutter_runtime::system_command::ScreenshotRequest;
use super::kms_state::ScreenshotBuffer;
use super::wayland_frontend::OutputCompositeSource;
use super::wire::SavedScreenshot;

const MAX_PENDING_SCREENSHOT_WRITES: usize = 2;
/// Saved screenshots the loop has not told the shell about yet.
const MAX_UNANNOUNCED_SCREENSHOTS: usize = 4;
const WRITER_IDLE_TIMEOUT: Duration = Duration::from_secs(10);
const BYTES_PER_PIXEL: usize = 4;

struct ScreenshotJob {
    pixels: Vec<u8>,
    width: u32,
    height: u32,
    shown: ShownArea,
}

/// What a screenshot shows, for the shell's preview of it.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct ShownArea {
    /// Scene logical pixels: x, y, width, height.
    rect: (f64, f64, f64, f64),
    monitor_id: Option<i64>,
    region: bool,
}

/// Saved screenshots, written by the worker and announced by the loop.
type SavedQueue = Arc<Mutex<VecDeque<SavedScreenshot>>>;

#[derive(Default)]
struct WriterState {
    jobs: VecDeque<ScreenshotJob>,
    active: bool,
    shutting_down: bool,
}

struct PanicActiveReset<'a>(&'a Mutex<WriterState>);

impl Drop for PanicActiveReset<'_> {
    fn drop(&mut self) {
        if thread::panicking() {
            self.0
                .lock()
                .unwrap_or_else(|error| error.into_inner())
                .active = false;
        }
    }
}

struct ScreenshotWriter {
    state: Arc<(Mutex<WriterState>, Condvar)>,
    worker: Option<JoinHandle<()>>,
    idle_timeout: Duration,
    handler: Arc<dyn Fn(ScreenshotJob) + Send + Sync>,
}

impl ScreenshotWriter {
    fn new(clipboard: ClipboardManager, saved: SavedQueue) -> Self {
        let handler = Arc::new(move |job: ScreenshotJob| {
            if let Some(screenshot) = handle_screenshot_job(job, &clipboard) {
                announce_saved(&saved, screenshot);
            }
        });
        Self::with_handler(WRITER_IDLE_TIMEOUT, handler)
    }

    fn with_handler(
        idle_timeout: Duration,
        handler: Arc<dyn Fn(ScreenshotJob) + Send + Sync>,
    ) -> Self {
        Self {
            state: Arc::new((Mutex::new(WriterState::default()), Condvar::new())),
            worker: None,
            idle_timeout,
            handler,
        }
    }

    fn queue(&mut self, job: ScreenshotJob) -> Result<(), Box<dyn Error>> {
        let (lock, wake) = &*self.state;
        let need_spawn = {
            let mut guard = lock.lock().unwrap_or_else(|error| error.into_inner());
            if guard.jobs.len() >= MAX_PENDING_SCREENSHOT_WRITES {
                warn!(
                    limit = MAX_PENDING_SCREENSHOT_WRITES,
                    "dropped screenshot because the writer queue is full"
                );
                return Ok(());
            }
            guard.jobs.push_back(job);
            if guard.active {
                wake.notify_one();
                false
            } else {
                guard.active = true;
                true
            }
        };
        if need_spawn {
            // Reap any prior worker that exited after idling so thread resources
            // are never left unjoined.
            if let Some(previous) = self.worker.take()
                && previous.join().is_err()
            {
                warn!("previous screenshot writer panicked");
            }
            let state = Arc::clone(&self.state);
            let handler = Arc::clone(&self.handler);
            let idle_timeout = self.idle_timeout;
            match thread::Builder::new()
                .name("denial-screenshot-writer".into())
                .spawn(move || run_writer_worker(state, handler, idle_timeout))
            {
                Ok(handle) => {
                    self.worker = Some(handle);
                }
                Err(error) => {
                    let mut guard = lock.lock().unwrap_or_else(|error| error.into_inner());
                    guard.active = false;
                    guard.jobs.pop_back();
                    return Err(error.into());
                }
            }
        }
        Ok(())
    }

    #[cfg(test)]
    fn is_active(&self) -> bool {
        self.state
            .0
            .lock()
            .unwrap_or_else(|error| error.into_inner())
            .active
    }
}

impl Drop for ScreenshotWriter {
    fn drop(&mut self) {
        let (lock, wake) = &*self.state;
        lock.lock()
            .unwrap_or_else(|error| error.into_inner())
            .shutting_down = true;
        wake.notify_one();
        if let Some(worker) = self.worker.take()
            && worker.join().is_err()
        {
            warn!("screenshot writer panicked during shutdown");
        }
    }
}

fn run_writer_worker(
    state: Arc<(Mutex<WriterState>, Condvar)>,
    handler: Arc<dyn Fn(ScreenshotJob) + Send + Sync>,
    idle_timeout: Duration,
) {
    crate::cpu_scheduling::normalize_current_worker("screenshot-writer");
    let (lock, wake) = &*state;
    let _panic_reset = PanicActiveReset(lock);
    loop {
        let job = {
            let mut guard = lock.lock().unwrap_or_else(|error| error.into_inner());
            let mut deadline: Option<Instant> = None;
            loop {
                if let Some(job) = guard.jobs.pop_front() {
                    break Some(job);
                }
                if guard.shutting_down {
                    guard.active = false;
                    break None;
                }
                let now = Instant::now();
                let until = *deadline.get_or_insert_with(|| {
                    now.checked_add(idle_timeout).unwrap_or(now)
                });
                let remaining = until.saturating_duration_since(now);
                if remaining.is_zero() {
                    guard.active = false;
                    break None;
                }
                let (next_guard, result) = wake
                    .wait_timeout(guard, remaining)
                    .unwrap_or_else(|error| error.into_inner());
                guard = next_guard;
                if result.timed_out() && guard.jobs.is_empty() {
                    guard.active = false;
                    break None;
                }
            }
        };
        let Some(job) = job else {
            return;
        };
        handler(job);
    }
}

fn handle_screenshot_job(
    job: ScreenshotJob,
    clipboard: &ClipboardManager,
) -> Option<SavedScreenshot> {
    let (width, height, shown) = (job.width, job.height, job.shown);
    let output = match write_png(job) {
        Ok(output) => output,
        Err(error) => {
            warn!(%error, "could not save screenshot");
            return None;
        }
    };
    info!(path = %output.path.display(), "saved screenshot");
    let clipboard_item_id = match clipboard.set_image_png(output.png) {
        Ok(item_id) => {
            info!(item_id, "published screenshot to the clipboard");
            // The loop hands the new selection to Wayland and the shell.
            crate::loop_wake::wake();
            Some(item_id)
        }
        Err(error) => {
            warn!(?error, "could not publish screenshot to the clipboard");
            None
        }
    };
    let Some(path) = output.path.to_str() else {
        warn!(path = %output.path.display(), "screenshot path is not UTF-8; the shell is not told");
        return None;
    };
    Some(saved_screenshot(
        path,
        width,
        height,
        shown,
        clipboard_item_id,
    ))
}

fn saved_screenshot(
    path: &str,
    pixel_width: u32,
    pixel_height: u32,
    shown: ShownArea,
    clipboard_item_id: Option<u64>,
) -> SavedScreenshot {
    let logical_width = shown.rect.2;
    SavedScreenshot {
        path: path.to_owned(),
        rect: shown.rect,
        scale: if logical_width > 0.0 {
            f64::from(pixel_width) / logical_width
        } else {
            1.0
        },
        pixel_width,
        pixel_height,
        clipboard_item_id,
        monitor_id: shown.monitor_id,
        region: shown.region,
    }
}

fn announce_saved(saved: &SavedQueue, screenshot: SavedScreenshot) {
    let mut queue = saved.lock().unwrap_or_else(|error| error.into_inner());
    if queue.len() >= MAX_UNANNOUNCED_SCREENSHOTS {
        queue.pop_front();
    }
    queue.push_back(screenshot);
    drop(queue);
    crate::loop_wake::wake();
}

struct ScreenshotSelection {
    request_id: u64,
    target_output: OutputId,
    atlas: AtlasPlan,
    buffer: ScreenshotBuffer,
    texture_id: Option<i64>,
    since: Instant,
    shell: ShellPreparation,
}

/// A whole-screen or region shot without selection, waiting for a frame
/// without cursor.
struct LiveScreenshot {
    request: ScreenshotRequest,
    since: Instant,
    /// The id the shell answers ScreenshotPending with.
    request_id: u64,
    shell: ShellPreparation,
}

/// How long a screenshot waits for frames without cursor before it takes
/// the screen as it is.
const CURSOR_FREE_FRAME_WAIT: Duration = Duration::from_secs(1);

/// How long a screenshot waits for the shell to clear its overlays (the
/// preview card of the last one) before it takes the screen as it is. A
/// shell that does not answer, such as one built before ScreenshotPending,
/// costs each screenshot this long.
const SHELL_PREPARATION_WAIT: Duration = Duration::from_millis(250);

/// Whether the shell has answered for a waiting screenshot.
#[derive(Clone, Copy, Debug, PartialEq)]
struct ShellPreparation {
    asked: Instant,
    answered: bool,
}

impl ShellPreparation {
    fn asked(at: Instant) -> Self {
        Self {
            asked: at,
            answered: false,
        }
    }

    /// The shot waits while the shell has neither answered nor run out of time.
    fn holds(&self, now: Instant) -> bool {
        !self.answered && now.saturating_duration_since(self.asked) < SHELL_PREPARATION_WAIT
    }
}

pub(super) struct ScreenshotManager {
    writer: ScreenshotWriter,
    selection: Option<ScreenshotSelection>,
    live: Option<LiveScreenshot>,
    next_request_id: u64,
    saved: SavedQueue,
}

impl ScreenshotManager {
    pub(super) fn new(clipboard: ClipboardManager) -> io::Result<Self> {
        let saved = SavedQueue::default();
        Ok(Self {
            writer: ScreenshotWriter::new(clipboard, Arc::clone(&saved)),
            selection: None,
            live: None,
            next_request_id: 1,
            saved,
        })
    }

    fn take_request_id(&mut self) -> u64 {
        let request_id = self.next_request_id.max(1);
        self.next_request_id = request_id.checked_add(1).unwrap_or(1);
        request_id
    }

    /// The next screenshot saved since the last call, for the shell.
    pub(super) fn take_saved(&mut self) -> Option<SavedScreenshot> {
        self.saved
            .lock()
            .unwrap_or_else(|error| error.into_inner())
            .pop_front()
    }

    /// The shell answered ScreenshotRegion or ScreenshotPending `request_id`.
    pub(super) fn shell_prepared(&mut self, request_id: u64) {
        if let Some(selection) = self
            .selection
            .as_mut()
            .filter(|selection| selection.request_id == request_id)
        {
            selection.shell.answered = true;
        }
        if let Some(live) = self
            .live
            .as_mut()
            .filter(|live| live.request_id == request_id)
        {
            live.shell.answered = true;
        }
    }

    /// Whether a waiting shot still waits for the shell.
    pub(super) fn waits_for_shell(&self, now: Instant) -> bool {
        let selection = self
            .selection
            .as_ref()
            .filter(|selection| selection.texture_id.is_none())
            .map(|selection| selection.shell);
        let live = self.live.as_ref().map(|live| live.shell);
        selection
            .into_iter()
            .chain(live)
            .any(|shell| shell.holds(now))
    }

    pub(super) fn begin_selection(
        &mut self,
        allocator: &mut GbmAllocator<DrmDeviceFd>,
        target_output: OutputId,
        atlas: AtlasPlan,
        modifier: Modifier,
    ) -> Result<Option<u64>, Box<dyn Error>> {
        if self.selection.is_some() {
            return Ok(None);
        }
        let buffer = ScreenshotBuffer::allocate(allocator, atlas.pixel_size, modifier)?;
        let request_id = self.take_request_id();
        let now = Instant::now();
        self.selection = Some(ScreenshotSelection {
            request_id,
            target_output,
            atlas,
            buffer,
            texture_id: None,
            since: now,
            shell: ShellPreparation::asked(now),
        });
        Ok(Some(request_id))
    }

    /// Queues a shot without selection and returns the id the shell is asked
    /// to prepare for. One waits at a time.
    pub(super) fn queue_live(&mut self, request: ScreenshotRequest) -> Option<u64> {
        if self.live.is_some() {
            return None;
        }
        let request_id = self.take_request_id();
        let now = Instant::now();
        self.live = Some(LiveScreenshot {
            request,
            since: now,
            request_id,
            shell: ShellPreparation::asked(now),
        });
        Some(request_id)
    }

    pub(super) fn take_live(&mut self) -> Option<ScreenshotRequest> {
        self.live.take().map(|live| live.request)
    }

    pub(super) fn selection_waiting(&self) -> bool {
        self.selection
            .as_ref()
            .is_some_and(|selection| selection.texture_id.is_none())
    }

    /// Since when a shot has been waiting for frames without cursor, if one is.
    pub(super) fn waiting_since(&self) -> Option<Instant> {
        let selection = self
            .selection
            .as_ref()
            .filter(|selection| selection.texture_id.is_none())
            .map(|selection| selection.since);
        let live = self.live.as_ref().map(|live| live.since);
        selection.into_iter().chain(live).min()
    }

    /// Whether the waiting shots have waited long enough to take the screen
    /// as it is.
    pub(super) fn waited_too_long(&self, now: Instant) -> bool {
        self.waiting_since()
            .is_some_and(|since| now.saturating_duration_since(since) >= CURSOR_FREE_FRAME_WAIT)
    }

    pub(super) fn capture_prepared_frame(
        &mut self,
        renderer: &mut GlesRenderer,
        runtime: &mut FlutterRuntime,
        sources: &mut [OutputCompositeSource],
    ) -> Result<Option<(u64, i64)>, Box<dyn Error>> {
        let Some(selection) = self.selection.as_mut() else {
            return Ok(None);
        };
        if selection.texture_id.is_some() {
            return Ok(None);
        }
        let atlas_size = atlas_physical_size(&selection.atlas)?;
        super::wayland_frontend::compose_output_targets_to_atlas(
            renderer,
            sources,
            atlas_size,
            &mut selection.buffer.dmabuf,
        )?;
        let texture_id = runtime
            .register_screenshot_texture(selection.buffer.dmabuf.clone(), selection.request_id)?;
        selection.texture_id = Some(texture_id);
        info!(
            request_id = selection.request_id,
            texture_id,
            width = selection.atlas.pixel_size.width,
            height = selection.atlas.pixel_size.height,
            "froze the screenshot selection canvas"
        );
        Ok(Some((selection.request_id, texture_id)))
    }

    pub(super) fn capture_live(
        &mut self,
        renderer: &mut GlesRenderer,
        allocator: &mut GbmAllocator<DrmDeviceFd>,
        atlas: &AtlasPlan,
        modifier: Modifier,
        sources: &mut [OutputCompositeSource],
        request: ScreenshotRequest,
    ) -> Result<(), Box<dyn Error>> {
        if request.request_id.is_some() {
            return Err(io::Error::other("region capture requires a frozen screenshot").into());
        }
        let source = project_request(request, atlas)
            .ok_or_else(|| io::Error::other("screenshot region is outside the canvas"))?;
        let shown = shown_area(request, atlas, None);
        let atlas_size = atlas_physical_size(atlas)?;
        let mut buffer = ScreenshotBuffer::allocate(allocator, atlas.pixel_size, modifier)?;
        super::wayland_frontend::compose_output_targets_to_atlas(
            renderer,
            sources,
            atlas_size,
            &mut buffer.dmabuf,
        )?;
        let pixels = super::wayland_frontend::copy_atlas_region_to_memory(
            renderer,
            &mut buffer.dmabuf,
            atlas_size,
            source,
        )?;
        self.queue_job(ScreenshotJob {
            pixels,
            width: u32::try_from(source.size.w)?,
            height: u32::try_from(source.size.h)?,
            shown,
        })
    }

    pub(super) fn finish_selection(
        &mut self,
        renderer: &mut GlesRenderer,
        runtime: &mut FlutterRuntime,
        request: ScreenshotRequest,
    ) -> Result<bool, Box<dyn Error>> {
        let Some(request_id) = request.request_id.map(|request_id| request_id.get()) else {
            return Ok(false);
        };
        let Some(selection) = self.selection.as_ref() else {
            return Ok(false);
        };
        if selection.request_id != request_id || selection.texture_id.is_none() {
            return Ok(false);
        }

        let mut selection = self
            .selection
            .take()
            .expect("matching screenshot selection disappeared");
        let capture_result = (|| {
            let source = project_request(request, &selection.atlas).ok_or_else(|| {
                io::Error::other("screenshot region is outside the frozen canvas")
            })?;
            let monitor_id = i64::try_from(selection.target_output.0).ok();
            let shown = shown_area(request, &selection.atlas, monitor_id);
            let pixels = super::wayland_frontend::copy_atlas_region_to_memory(
                renderer,
                &mut selection.buffer.dmabuf,
                atlas_physical_size(&selection.atlas)?,
                source,
            )?;
            self.queue_job(ScreenshotJob {
                pixels,
                width: u32::try_from(source.size.w)?,
                height: u32::try_from(source.size.h)?,
                shown,
            })
        })();
        let teardown_result = teardown_selection(runtime, &selection);
        capture_result?;
        teardown_result?;
        Ok(true)
    }

    pub(super) fn cancel_selection(
        &mut self,
        runtime: &mut FlutterRuntime,
        request_id: Option<u64>,
    ) -> Result<Option<u64>, Box<dyn Error>> {
        let Some(selection) = self.selection.as_ref() else {
            return Ok(None);
        };
        if request_id.is_some_and(|request_id| request_id != selection.request_id) {
            return Ok(None);
        }
        let selection = self
            .selection
            .take()
            .expect("matching screenshot selection disappeared");
        teardown_selection(runtime, &selection)?;
        Ok(Some(selection.request_id))
    }

    pub(super) fn target_output(&self) -> Option<OutputId> {
        self.selection
            .as_ref()
            .map(|selection| selection.target_output)
    }

    pub(super) fn request_id(&self) -> Option<u64> {
        self.selection
            .as_ref()
            .map(|selection| selection.request_id)
    }

    pub(super) fn topology_epoch(&self) -> Option<u64> {
        self.selection
            .as_ref()
            .map(|selection| selection.atlas.topology_epoch)
    }

    fn queue_job(&mut self, job: ScreenshotJob) -> Result<(), Box<dyn Error>> {
        self.writer.queue(job)
    }
}

fn teardown_selection(
    runtime: &mut FlutterRuntime,
    selection: &ScreenshotSelection,
) -> Result<(), Box<dyn Error>> {
    if let Some(texture_id) = selection.texture_id {
        runtime.unregister_screenshot_texture(texture_id)?;
    }
    Ok(())
}

fn atlas_physical_size(atlas: &AtlasPlan) -> Result<Size<i32, Physical>, Box<dyn Error>> {
    Ok((
        i32::try_from(atlas.pixel_size.width)?,
        i32::try_from(atlas.pixel_size.height)?,
    )
        .into())
}

fn project_request(
    request: ScreenshotRequest,
    atlas: &AtlasPlan,
) -> Option<Rectangle<i32, Physical>> {
    let (logical_width, logical_height) = atlas.logical_size;
    if logical_width <= 0.0 || logical_height <= 0.0 {
        return None;
    }
    let (x, y, width, height) = request
        .region
        .map_or((0.0, 0.0, logical_width, logical_height), |region| {
            (region.x, region.y, region.width, region.height)
        });
    let left = x.clamp(0.0, logical_width);
    let top = y.clamp(0.0, logical_height);
    let right = (x + width).clamp(0.0, logical_width);
    let bottom = (y + height).clamp(0.0, logical_height);
    if right <= left || bottom <= top {
        return None;
    }

    let pixel_width = f64::from(atlas.pixel_size.width);
    let pixel_height = f64::from(atlas.pixel_size.height);
    let project_x = |edge: f64| (edge * pixel_width / logical_width).round() as i64;
    let project_y = |edge: f64| (edge * pixel_height / logical_height).round() as i64;
    let pixel_left = project_x(left).clamp(0, i64::from(atlas.pixel_size.width));
    let pixel_top = project_y(top).clamp(0, i64::from(atlas.pixel_size.height));
    let pixel_right = project_x(right).clamp(0, i64::from(atlas.pixel_size.width));
    let pixel_bottom = project_y(bottom).clamp(0, i64::from(atlas.pixel_size.height));
    let width = pixel_right.checked_sub(pixel_left)?.max(1);
    let height = pixel_bottom.checked_sub(pixel_top)?.max(1);
    Some(Rectangle::new(
        (
            i32::try_from(pixel_left).ok()?,
            i32::try_from(pixel_top).ok()?,
        )
            .into(),
        (i32::try_from(width).ok()?, i32::try_from(height).ok()?).into(),
    ))
}

/// The part of the canvas `request` takes, clamped as `project_request`
/// clamps it, in logical pixels.
fn shown_area(request: ScreenshotRequest, atlas: &AtlasPlan, monitor_id: Option<i64>) -> ShownArea {
    clamped_area(request, atlas.logical_size, monitor_id)
}

fn clamped_area(
    request: ScreenshotRequest,
    (logical_width, logical_height): (f64, f64),
    monitor_id: Option<i64>,
) -> ShownArea {
    let Some(region) = request.region else {
        return ShownArea {
            rect: (0.0, 0.0, logical_width, logical_height),
            monitor_id,
            region: false,
        };
    };
    let left = region.x.clamp(0.0, logical_width);
    let top = region.y.clamp(0.0, logical_height);
    let right = (region.x + region.width).clamp(0.0, logical_width);
    let bottom = (region.y + region.height).clamp(0.0, logical_height);
    ShownArea {
        rect: (left, top, right - left, bottom - top),
        monitor_id,
        region: true,
    }
}

struct WrittenScreenshot {
    path: PathBuf,
    png: Vec<u8>,
}

struct ScreenshotPngSink {
    file: BufWriter<File>,
    clipboard: Vec<u8>,
}

impl Write for ScreenshotPngSink {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        let written = self.file.write(data)?;
        self.clipboard.extend_from_slice(&data[..written]);
        Ok(written)
    }

    fn flush(&mut self) -> io::Result<()> {
        self.file.flush()
    }
}

fn write_png(mut job: ScreenshotJob) -> Result<WrittenScreenshot, Box<dyn Error + Send + Sync>> {
    let expected = usize::try_from(job.width)?
        .checked_mul(usize::try_from(job.height)?)
        .and_then(|pixels| pixels.checked_mul(BYTES_PER_PIXEL))
        .ok_or_else(|| io::Error::other("screenshot payload size overflow"))?;
    if job.pixels.len() != expected {
        return Err(io::Error::other("screenshot payload has the wrong size").into());
    }

    // DRM XRGB8888 is B, G, R, X in little-endian memory. PNG expects RGBA.
    for pixel in job.pixels.as_chunks_mut::<BYTES_PER_PIXEL>().0 {
        pixel.swap(0, 2);
        pixel[3] = u8::MAX;
    }

    let directory = screenshot_directory()?;
    fs::create_dir_all(&directory)?;
    let (file, path) = create_screenshot_file(&directory)?;
    let mut sink = ScreenshotPngSink {
        file: BufWriter::new(file),
        clipboard: Vec::new(),
    };
    {
        let mut encoder = png::Encoder::new(&mut sink, job.width, job.height);
        encoder.set_color(png::ColorType::Rgba);
        encoder.set_depth(png::BitDepth::Eight);
        let mut writer = encoder.write_header()?;
        writer.write_image_data(&job.pixels)?;
        writer.finish()?;
    }
    sink.flush()?;
    Ok(WrittenScreenshot {
        path,
        png: sink.clipboard,
    })
}

fn screenshot_directory() -> io::Result<PathBuf> {
    if let Some(directory) = std::env::var_os("DENIAL_SCREENSHOT_DIR")
        && !directory.is_empty()
    {
        return Ok(PathBuf::from(directory));
    }
    let home = std::env::var_os("HOME")
        .filter(|home| !home.is_empty())
        .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "HOME is not set"))?;
    Ok(PathBuf::from(home).join("Pictures").join("Screenshots"))
}

fn create_screenshot_file(directory: &Path) -> io::Result<(File, PathBuf)> {
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(io::Error::other)?;
    let stem = format!("Screenshot-{}-{:03}", now.as_secs(), now.subsec_millis());
    for suffix in 0..100u8 {
        let suffix = (suffix != 0).then(|| format!("-{suffix}"));
        let name = OsString::from(format!(
            "{}{suffix}.png",
            stem,
            suffix = suffix.as_deref().unwrap_or_default()
        ));
        let path = directory.join(name);
        match OpenOptions::new().write(true).create_new(true).open(&path) {
            Ok(file) => return Ok((file, path)),
            Err(error) if error.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(error) => return Err(error),
        }
    }
    Err(io::Error::new(
        io::ErrorKind::AlreadyExists,
        "could not allocate a unique screenshot filename",
    ))
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::thread::ThreadId;

    use super::*;

    fn dummy_job(width: u32) -> ScreenshotJob {
        ScreenshotJob {
            pixels: Vec::new(),
            width,
            height: 1,
            shown: ShownArea::default(),
        }
    }

    #[test]
    fn a_shot_waits_for_the_shell_until_it_answers_or_runs_out_of_time() {
        let asked = Instant::now();
        let mut shell = ShellPreparation::asked(asked);
        assert!(shell.holds(asked));
        assert!(shell.holds(asked + SHELL_PREPARATION_WAIT - Duration::from_millis(1)));
        assert!(!shell.holds(asked + SHELL_PREPARATION_WAIT));
        shell.answered = true;
        assert!(!shell.holds(asked));
    }

    #[test]
    fn a_saved_region_reports_what_it_shows_at_its_own_scale() {
        let request = ScreenshotRequest {
            request_id: std::num::NonZeroU64::new(5),
            region: Some(
                super::super::flutter_runtime::system_command::ScreenshotRegion {
                    x: -10.0,
                    y: 100.0,
                    width: 210.0,
                    height: 50.0,
                },
            ),
        };
        let atlas_size = (405.0, 896.0);
        let shown = clamped_area(request, atlas_size, Some(3));
        assert_eq!(shown.rect, (0.0, 100.0, 200.0, 50.0));
        assert!(shown.region);
        let saved = saved_screenshot("/tmp/s.png", 600, 150, shown, Some(9));
        assert_eq!(saved.scale, 3.0);
        assert_eq!(saved.monitor_id, Some(3));
        assert_eq!(saved.clipboard_item_id, Some(9));

        let whole = ScreenshotRequest {
            request_id: None,
            region: None,
        };
        let shown = clamped_area(whole, atlas_size, None);
        assert_eq!(shown.rect, (0.0, 0.0, 405.0, 896.0));
        assert!(!shown.region);
    }

    #[test]
    fn writer_starts_lazily_and_drops_without_spawning() {
        let called = Arc::new(AtomicUsize::new(0));
        let called_clone = Arc::clone(&called);
        let writer = ScreenshotWriter::with_handler(
            Duration::from_millis(50),
            Arc::new(move |_| {
                called_clone.fetch_add(1, Ordering::SeqCst);
            }),
        );
        assert!(writer.worker.is_none());
        assert!(!writer.is_active());
        drop(writer);
        assert_eq!(called.load(Ordering::SeqCst), 0);
    }

    #[test]
    fn writer_exits_after_idle_timeout_and_respawns_on_next_job() {
        let recorded = Arc::new(Mutex::new(Vec::<(u32, ThreadId)>::new()));
        let recorded_clone = Arc::clone(&recorded);
        let mut writer = ScreenshotWriter::with_handler(
            Duration::from_millis(40),
            Arc::new(move |job| {
                recorded_clone
                    .lock()
                    .unwrap()
                    .push((job.width, thread::current().id()));
            }),
        );

        writer.queue(dummy_job(1)).unwrap();
        let deadline = Instant::now() + Duration::from_secs(2);
        while writer.is_active() && Instant::now() < deadline {
            thread::sleep(Duration::from_millis(10));
        }
        assert!(
            !writer.is_active(),
            "screenshot writer should exit after staying idle"
        );

        writer.queue(dummy_job(2)).unwrap();
        drop(writer);

        let jobs = recorded.lock().unwrap();
        assert_eq!(jobs.len(), 2);
        assert_eq!(jobs[0].0, 1);
        assert_eq!(jobs[1].0, 2);
        assert_ne!(
            jobs[0].1, jobs[1].1,
            "second screenshot after idle exit should spawn a fresh worker thread"
        );
    }

    #[test]
    fn drop_drains_in_flight_jobs_before_returning() {
        let completed = Arc::new(AtomicUsize::new(0));
        let completed_clone = Arc::clone(&completed);
        let mut writer = ScreenshotWriter::with_handler(
            Duration::from_secs(10),
            Arc::new(move |_| {
                thread::sleep(Duration::from_millis(20));
                completed_clone.fetch_add(1, Ordering::SeqCst);
            }),
        );

        writer.queue(dummy_job(1)).unwrap();
        writer.queue(dummy_job(2)).unwrap();
        drop(writer);

        assert_eq!(completed.load(Ordering::SeqCst), 2);
    }
}
