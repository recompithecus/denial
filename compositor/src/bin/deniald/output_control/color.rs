use super::*;
use crate::{color_grade, icc, output_color, plane_color};

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ColorCorrectionParams {
    enabled: bool,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct HdrParams {
    output: String,
    enabled: bool,
    /// SDR white in cd/m²; the default when absent.
    #[serde(default)]
    white: Option<f64>,
    #[serde(default)]
    primaries: output_color::SignalPrimaries,
}

fn hdr_state() -> Value {
    let outputs = output_color::hdr_displays()
        .into_iter()
        .map(|display| {
            json!({
                "output": display.name,
                "max_luminance": display.display.max_luminance,
                "max_frame_average": display.display.max_frame_average,
                "min_luminance": display.display.min_luminance,
                "active": display.active.is_some(),
                "white": display.active.map(|mode| mode.white),
                "primaries": display.active.map(|mode| mode.primaries.name()),
                "requested_white": output_color::hdr_request(&display.name)
                    .map(|mode| mode.white),
            })
        })
        .collect::<Vec<_>>();
    json!({"outputs": outputs})
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct IccParams {
    output: String,
    /// The profile to load, or none to remove the display's profile.
    #[serde(default)]
    path: Option<PathBuf>,
}

/// Every output with its display and the ICC profile assigned to it.
fn icc_state() -> Value {
    let outputs = output_color::displays()
        .into_iter()
        .map(|display| {
            let profile = display
                .identity
                .as_deref()
                .and_then(output_color::display_profile)
                .map(|profile| {
                    let curves = profile.profile.trc.is_some() || profile.profile.vcgt.is_some();
                    // Where the curves are now: off with correction or in
                    // HDR, otherwise as the gamma controller last applied
                    // them (pending until it has).
                    let curves = curves.then(|| {
                        if !output_color::correction_enabled() {
                            "correction_off"
                        } else if output_color::hdr_output(display.id).is_some() {
                            "hdr"
                        } else {
                            output_color::calibration_status(display.id)
                                .map_or("pending", |status| status.name())
                        }
                    });
                    json!({
                        "path": profile.path,
                        "description": profile.profile.description,
                        "matrix": profile.profile.colorants.is_some(),
                        "gamut_from_table": profile.profile.from_table,
                        "gamut_correction": profile.correction.is_some(),
                        "tone_curves": profile.profile.trc.is_some(),
                        "calibration": profile.profile.vcgt.is_some(),
                        "curves": curves,
                    })
                });
            json!({
                "output": display.name,
                "display": display.identity,
                "profile": profile,
            })
        })
        .collect::<Vec<_>>();
    json!({"outputs": outputs})
}

/// Where each output does the desktop look, as its pools were last built.
fn color_outputs_state() -> Value {
    let look = output_color::desktop_lut().is_some();
    let outputs = output_color::displays()
        .into_iter()
        .map(|display| {
            let placement = display.look;
            let refused = output_color::crtc_grade_refused(display.id);
            let stage = |has: bool| {
                if has && !refused {
                    "display"
                } else {
                    placement.name()
                }
            };
            let now = if !look {
                "none"
            } else if output_color::look_would_copy(display.id, display.crtc) {
                placement.name()
            } else {
                "display"
            };
            json!({
                "output": display.name,
                "display": display.identity,
                "matrix": stage(display.crtc.matrix),
                "curves": stage(display.crtc.curves),
                "table": placement.name(),
                "reason": placement.reason(),
                "now": now,
            })
        })
        .collect::<Vec<_>>();
    json!({"outputs": outputs})
}

fn change_icc(
    params: IccParams,
    events: &SyncSender<ControlEvent>,
) -> Result<Value, (&'static str, String)> {
    let display = output_color::displays()
        .into_iter()
        .find(|display| display.name == params.output)
        .ok_or_else(|| {
            (
                "invalid_params",
                format!("{} is not a connected output", params.output),
            )
        })?;
    let identity = display.identity.ok_or_else(|| {
        (
            "unavailable",
            format!("{} has no EDID to keep a profile for", params.output),
        )
    })?;
    let profile = params.path.as_deref().map(load_icc).transpose()?;
    let path = profile.as_ref().map(|profile| profile.path.clone());
    output_color::set_display_profile(&identity, profile);
    // The gamut correction may appear or go, and with it the scene copy;
    // the gamma LUTs are composed again once the pools are rebuilt.
    let _ = events.try_send(ControlEvent::RebuildOutputs);
    save_color(events, ColorChange::Icc(identity, path));
    Ok(icc_state())
}

fn load_icc(path: &Path) -> Result<output_color::DisplayProfile, (&'static str, String)> {
    let limit = icc::MAX_PROFILE_BYTES as u64;
    let file =
        fs::File::open(path).map_err(|error| ("io", format!("{}: {error}", path.display())))?;
    let mut data = Vec::new();
    file.take(limit + 1)
        .read_to_end(&mut data)
        .map_err(|error| ("io", format!("{}: {error}", path.display())))?;
    if data.len() as u64 > limit {
        return Err((
            "invalid_profile",
            format!("{} is larger than 32 MiB", path.display()),
        ));
    }
    let profile = icc::parse(&data)
        .map_err(|error| ("invalid_profile", format!("{}: {error}", path.display())))?;
    if profile.colorants.is_none() && profile.vcgt.is_none() {
        return Err((
            "invalid_profile",
            format!(
                "{}: the profile has no matrix/TRC part, no device-to-PCS table \
                 and no calibration curves",
                path.display()
            ),
        ));
    }
    Ok(output_color::DisplayProfile::new(
        saved_lut_path(path),
        profile,
    ))
}

fn change_hdr(
    params: HdrParams,
    events: &SyncSender<ControlEvent>,
) -> Result<Value, (&'static str, String)> {
    if !output_color::hdr_displays()
        .iter()
        .any(|display| display.name == params.output)
    {
        return Err((
            "invalid_params",
            format!("{} is not a connected HDR display", params.output),
        ));
    }
    let white = match (params.enabled, params.white) {
        (false, _) => None,
        (true, None) => Some(output_color::DEFAULT_SDR_WHITE),
        (true, Some(white)) if output_color::SDR_WHITE_RANGE.contains(&white) => Some(white),
        (true, Some(white)) => {
            let range = output_color::SDR_WHITE_RANGE;
            return Err((
                "invalid_params",
                format!(
                    "SDR white {white} is outside {}..={} cd/m²",
                    range.start(),
                    range.end()
                ),
            ));
        }
    };
    let mode = white.map(|white| output_color::HdrMode {
        white,
        primaries: params.primaries,
    });
    if output_color::hdr_request(&params.output) != mode {
        output_color::set_hdr_request(&params.output, mode);
        // The signal, the scene format and Flutter's targets all change.
        let _ = events.try_send(ControlEvent::RebuildOutputs);
        save_color(events, ColorChange::Hdr(params.output, mode));
    }
    Ok(hdr_state())
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct ColorLutParams {
    path: PathBuf,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct AppLutParams {
    app_id: String,
    #[serde(default)]
    path: Option<PathBuf>,
}

fn app_luts_state() -> Value {
    let apps = output_color::app_luts()
        .into_iter()
        .map(|(app_id, lut)| json!({"app_id": app_id, "size": lut.size, "title": lut.title}))
        .collect::<Vec<_>>();
    json!({"apps": apps})
}

/// The largest `.cube` file read: a 65³ LUT in plain decimals.
const MAX_CUBE_BYTES: u64 = 16 * 1024 * 1024;

fn desktop_lut_state() -> Value {
    let lut = output_color::desktop_lut();
    json!({"lut": lut.map(|lut| json!({"size": lut.size, "title": lut.title}))})
}

struct DesktopBakeJob {
    look: color_grade::Look,
    keep: bool,
    generation: u64,
    events: Option<SyncSender<ControlEvent>>,
}

struct AppBakeJob {
    look: color_grade::Look,
    generation: u64,
    events: Option<SyncSender<ControlEvent>>,
}

#[derive(Default)]
struct LutBakeQueue {
    desktop: Option<DesktopBakeJob>,
    apps: BTreeMap<String, AppBakeJob>,
}

/// Lazily-started `SCHED_OTHER` worker that bakes 3D color-grading LUTs off
/// the control and compositor threads, coalescing rapid slider moves so only
/// the latest parameters per target are baked.
struct LutBakeWorker {
    shared: Arc<(Mutex<LutBakeQueue>, Condvar)>,
}

impl LutBakeWorker {
    fn global() -> Option<&'static Self> {
        static WORKER: OnceLock<Option<LutBakeWorker>> = OnceLock::new();
        WORKER
            .get_or_init(|| {
                let shared = Arc::new((Mutex::new(LutBakeQueue::default()), Condvar::new()));
                let worker_shared = Arc::clone(&shared);
                match thread::Builder::new()
                    .name("denial-lut-bake".into())
                    .spawn(move || {
                        crate::cpu_scheduling::normalize_current_worker("lut-bake");
                        run_lut_bake_worker(&worker_shared);
                    }) {
                    Ok(_) => Some(Self { shared }),
                    Err(error) => {
                        warn!(%error, "could not start 3D LUT bake worker");
                        None
                    }
                }
            })
            .as_ref()
    }

    fn enqueue_desktop(
        &self,
        look: color_grade::Look,
        keep: bool,
        generation: u64,
        events: Option<SyncSender<ControlEvent>>,
    ) {
        let (queue, changed) = &*self.shared;
        {
            let mut guard = queue.lock().unwrap_or_else(PoisonError::into_inner);
            guard.desktop = Some(DesktopBakeJob {
                look,
                keep,
                generation,
                events,
            });
        }
        changed.notify_one();
    }

    fn enqueue_app(
        &self,
        app_id: String,
        look: color_grade::Look,
        generation: u64,
        events: Option<SyncSender<ControlEvent>>,
    ) {
        let (queue, changed) = &*self.shared;
        {
            let mut guard = queue.lock().unwrap_or_else(PoisonError::into_inner);
            guard.apps.insert(
                app_id,
                AppBakeJob {
                    look,
                    generation,
                    events,
                },
            );
        }
        changed.notify_one();
    }
}

fn run_lut_bake_worker(shared: &(Mutex<LutBakeQueue>, Condvar)) {
    let (queue, changed) = shared;
    loop {
        let (desktop_job, app_job) = {
            let mut guard = queue.lock().unwrap_or_else(PoisonError::into_inner);
            while guard.desktop.is_none() && guard.apps.is_empty() {
                guard = changed.wait(guard).unwrap_or_else(PoisonError::into_inner);
            }
            if let Some(job) = guard.desktop.take() {
                (Some(job), None)
            } else {
                (None, guard.apps.pop_first())
            }
        };

        if let Some(job) = desktop_job {
            let baked = job.look.baked_arc(job.keep);
            if color_grade::desktop_look_generation() == job.generation {
                output_color::set_desktop_lut_arc(baked);
                if let Some(events) = &job.events {
                    let _ = events.try_send(ControlEvent::RepaintOutputs);
                }
                denial_platform::loop_wake::wake();
            }
        }
        if let Some((app_id, job)) = app_job {
            let baked = job.look.baked_arc(false);
            if color_grade::app_look_generation(&app_id) == job.generation {
                output_color::set_app_lut_arc(&app_id, baked);
                if let Some(events) = &job.events {
                    let _ = events.try_send(ControlEvent::RepaintApp(app_id));
                }
                denial_platform::loop_wake::wake();
            }
        }
    }
}

/// Repaints with the new look. Gaining or losing one also rebuilds the pools
/// of outputs that copy their scene only for the look: the event loop
/// compares each installed pool with the look (`synchronize_plane_color`).
fn change_desktop_lut(lut: Option<Arc<output_color::Lut>>, events: &SyncSender<ControlEvent>) {
    output_color::set_desktop_lut_arc(lut);
    // A full queue already holds work that draws a new frame.
    let _ = events.try_send(ControlEvent::RepaintOutputs);
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct GradeTarget {
    /// The desktop when absent.
    #[serde(default)]
    app_id: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct GradeParams {
    #[serde(default)]
    app_id: Option<String>,
    grade: color_grade::Grade,
    /// False while a control is still moving: the change shows, the save
    /// waits for the release.
    #[serde(default = "saves_by_default")]
    save: bool,
}

fn saves_by_default() -> bool {
    true
}

fn grade_state(app_id: Option<&str>) -> Value {
    let look = match app_id {
        Some(app_id) => color_grade::app_look(app_id),
        None => color_grade::desktop_look(),
    };
    json!({
        "app_id": app_id,
        "grade": look.grade,
        "base": look.base.as_ref().and_then(|base| base.title.clone()),
    })
}

fn change_grade(
    params: GradeParams,
    events: &SyncSender<ControlEvent>,
) -> Result<Value, (&'static str, String)> {
    params
        .grade
        .validate()
        .map_err(|error| ("invalid_params", error))?;
    let saved = Some(params.grade).filter(|grade| !grade.is_neutral());
    match params.app_id.as_deref() {
        Some("") => return Err(("invalid_params", "app_id is empty".to_owned())),
        Some(app_id) => {
            change_app_look_async(app_id, |look| look.grade = params.grade, Some(events));
            if params.save {
                save_color(events, ColorChange::AppGrade(app_id.to_owned(), saved));
            }
        }
        None => {
            change_desktop_look_async(|look| look.grade = params.grade, events);
            if params.save {
                save_color(events, ColorChange::DesktopGrade(saved));
            }
        }
    }
    Ok(grade_state(params.app_id.as_deref()))
}

fn change_desktop_look(
    change: impl FnOnce(&mut color_grade::Look),
    events: &SyncSender<ControlEvent>,
) {
    color_grade::change_desktop_look(change, |lut| change_desktop_lut(lut.map(Arc::new), events));
}

fn change_desktop_look_async(
    change: impl FnOnce(&mut color_grade::Look),
    events: &SyncSender<ControlEvent>,
) {
    let (look, keep, generation) = color_grade::update_desktop_look(change);
    if !look.needs_bake(keep) {
        if color_grade::desktop_look_generation() == generation {
            change_desktop_lut(look.baked_arc(keep), events);
        }
        return;
    }
    if let Some(worker) = LutBakeWorker::global() {
        worker.enqueue_desktop(look, keep, generation, Some(events.clone()));
    } else if color_grade::desktop_look_generation() == generation {
        change_desktop_lut(look.baked_arc(keep), events);
    }
}

fn change_app_look_async(
    app_id: &str,
    change: impl FnOnce(&mut color_grade::Look),
    events: Option<&SyncSender<ControlEvent>>,
) {
    let (look, generation) = color_grade::update_app_look(app_id, change);
    if !look.needs_bake(false) {
        if color_grade::app_look_generation(app_id) == generation {
            output_color::set_app_lut_arc(app_id, look.baked_arc(false));
            if let Some(events) = events {
                let _ = events.try_send(ControlEvent::RepaintApp(app_id.to_owned()));
            }
        }
        return;
    }
    if let Some(worker) = LutBakeWorker::global() {
        worker.enqueue_app(app_id.to_owned(), look, generation, events.cloned());
    } else if color_grade::app_look_generation(app_id) == generation {
        output_color::set_app_lut_arc(app_id, look.baked_arc(false));
        if let Some(events) = events {
            let _ = events.try_send(ControlEvent::RepaintApp(app_id.to_owned()));
        }
    }
}

fn save_color(events: &SyncSender<ControlEvent>, change: ColorChange) {
    if let Err(error) = events.try_send(ControlEvent::SaveColor(change)) {
        warn!(%error, "display color change applies but was not saved");
    }
}

/// The LUT path to save: the one the file was read from.
fn saved_lut_path(path: &Path) -> PathBuf {
    fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf())
}

/// Applies the saved display color before the first outputs are built. A LUT
/// that no longer reads is skipped and stays saved.
pub(crate) fn restore_color(color: &ColorSettings) {
    output_color::set_correction(color.correction);
    let base = |path: Option<&PathBuf>, app_id: Option<&str>| {
        let path = path?;
        match load_cube(path) {
            Ok(lut) => Some(Arc::new(lut)),
            Err((_, error)) => {
                warn!(%error, app_id, "saved LUT is unavailable");
                None
            }
        }
    };
    let (desktop_look, keep, desktop_generation) = color_grade::update_desktop_look(|look| {
        look.base = base(color.desktop_lut.as_ref(), None);
        look.grade = color.desktop_grade.unwrap_or_default();
    });
    if !desktop_look.needs_bake(keep) {
        if color_grade::desktop_look_generation() == desktop_generation {
            output_color::set_desktop_lut_arc(desktop_look.baked_arc(keep));
        }
    } else if let Some(worker) = LutBakeWorker::global() {
        worker.enqueue_desktop(desktop_look, keep, desktop_generation, None);
    } else if color_grade::desktop_look_generation() == desktop_generation {
        output_color::set_desktop_lut_arc(desktop_look.baked_arc(keep));
    }
    let apps = color
        .app_luts
        .keys()
        .chain(color.app_grades.keys())
        .collect::<std::collections::BTreeSet<_>>();
    for app_id in apps {
        change_app_look_async(
            app_id,
            |look| {
                look.base = base(color.app_luts.get(app_id), Some(app_id));
                look.grade = color.app_grades.get(app_id).copied().unwrap_or_default();
            },
            None,
        );
    }
    for (output, mode) in &color.hdr {
        output_color::set_hdr_request(output, Some(*mode));
    }
    for (identity, path) in &color.icc {
        match load_icc(path) {
            Ok(profile) => output_color::set_display_profile(identity, Some(profile)),
            Err((_, error)) => warn!(%error, identity, "saved ICC profile is unavailable"),
        }
    }
}

fn load_cube(path: &Path) -> Result<output_color::Lut, (&'static str, String)> {
    let file =
        fs::File::open(path).map_err(|error| ("io", format!("{}: {error}", path.display())))?;
    let mut text = String::new();
    file.take(MAX_CUBE_BYTES + 1)
        .read_to_string(&mut text)
        .map_err(|error| ("io", format!("{}: {error}", path.display())))?;
    if text.len() as u64 > MAX_CUBE_BYTES {
        return Err((
            "invalid_lut",
            format!("{} is larger than 16 MiB", path.display()),
        ));
    }
    let mut lut = output_color::parse_cube(&text)
        .map_err(|error| ("invalid_lut", format!("{}: {error}", path.display())))?;
    // Without a TITLE line, a look goes by its file name.
    if lut.title.is_none() {
        lut.title = path
            .file_stem()
            .map(|stem| stem.to_string_lossy().into_owned());
    }
    Ok(lut)
}

pub(super) fn response(request: RequestEnvelope, events: &SyncSender<ControlEvent>) -> Value {
    match request.method.as_str() {
        "color.correction.get" => success_response(
            request.id,
            json!({"enabled": output_color::correction_enabled()}),
        ),
        "color.lut.get" => success_response(request.id, desktop_lut_state()),
        "color.hdr.get" => success_response(request.id, hdr_state()),
        "color.icc.get" => success_response(request.id, icc_state()),
        "color.outputs.get" => success_response(request.id, color_outputs_state()),
        "color.icc.set" => match serde_json::from_value::<IccParams>(request.params) {
            Ok(params) => match change_icc(params, events) {
                Ok(state) => success_response(request.id, state),
                Err((code, message)) => error_response(Some(request.id), code, message),
            },
            Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
        },
        "color.hdr.set" => match serde_json::from_value::<HdrParams>(request.params) {
            Ok(params) => match change_hdr(params, events) {
                Ok(state) => success_response(request.id, state),
                Err((code, message)) => error_response(Some(request.id), code, message),
            },
            Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
        },
        "color.app.lut.get" => success_response(request.id, app_luts_state()),
        "color.grade.get" => match serde_json::from_value::<GradeTarget>(request.params) {
            Ok(target) => success_response(request.id, grade_state(target.app_id.as_deref())),
            Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
        },
        "color.grade.set" => match serde_json::from_value::<GradeParams>(request.params) {
            Ok(params) => match change_grade(params, events) {
                Ok(state) => success_response(request.id, state),
                Err((code, message)) => error_response(Some(request.id), code, message),
            },
            Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
        },
        "color.tune.prepare" => {
            color_grade::keep_desktop_look();
            let mut ready = output_color::desktop_lut().is_some();
            if !ready {
                change_desktop_look(|_| {}, events);
                // Planes and existing copies show the new look at once;
                // outputs that copy their scene only for a look are rebuilt
                // first.
                ready = plane_color::look_ready();
                if !ready {
                    let _ = events.try_send(ControlEvent::ReopenColorTuning);
                }
            }
            success_response(request.id, json!({"ready": ready}))
        }
        "color.tune.open" => match events.try_send(ControlEvent::OpenColorTuning) {
            Ok(()) => success_response(request.id, json!({})),
            Err(error) => error_response(Some(request.id), "busy", error.to_string()),
        },
        "color.app.lut.load" | "color.app.lut.clear" => {
            match serde_json::from_value::<AppLutParams>(request.params) {
                Ok(AppLutParams { app_id, .. }) if app_id.is_empty() => {
                    error_response(Some(request.id), "invalid_params", "app_id is empty")
                }
                Ok(AppLutParams { app_id, path }) => {
                    let params_path = path.clone();
                    let lut = match (request.method.as_str(), path) {
                        ("color.app.lut.load", Some(path)) => match load_cube(&path) {
                            Ok(lut) => Ok(Some(lut)),
                            Err(error) => Err(error),
                        },
                        ("color.app.lut.load", None) => {
                            Err(("invalid_params", "path is required".to_owned()))
                        }
                        _ => Ok(None),
                    };
                    match lut {
                        Ok(lut) => {
                            let saved = params_path
                                .filter(|_| lut.is_some())
                                .map(|path| saved_lut_path(&path));
                            change_app_look_async(
                                &app_id,
                                |look| look.base = lut.map(Arc::new),
                                Some(events),
                            );
                            save_color(events, ColorChange::AppLut(app_id, saved));
                            success_response(request.id, app_luts_state())
                        }
                        Err((code, message)) => error_response(Some(request.id), code, message),
                    }
                }
                Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
            }
        }
        "color.lut.load" => match serde_json::from_value::<ColorLutParams>(request.params) {
            Ok(params) => match load_cube(&params.path) {
                Ok(lut) => {
                    change_desktop_look_async(|look| look.base = Some(Arc::new(lut)), events);
                    save_color(
                        events,
                        ColorChange::DesktopLut(Some(saved_lut_path(&params.path))),
                    );
                    success_response(request.id, desktop_lut_state())
                }
                Err((code, message)) => error_response(Some(request.id), code, message),
            },
            Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
        },
        "color.lut.clear" => {
            change_desktop_look_async(|look| look.base = None, events);
            save_color(events, ColorChange::DesktopLut(None));
            success_response(request.id, desktop_lut_state())
        }
        "color.correction.set" => {
            match serde_json::from_value::<ColorCorrectionParams>(request.params) {
                Ok(params) => {
                    output_color::set_correction(params.enabled);
                    // A full queue already holds work that draws a new frame.
                    let _ = events.try_send(ControlEvent::RepaintOutputs);
                    let _ = events.try_send(ControlEvent::ReapplyGamma);
                    save_color(events, ColorChange::Correction(params.enabled));
                    success_response(request.id, json!({"enabled": params.enabled}))
                }
                Err(error) => error_response(Some(request.id), "invalid_params", error.to_string()),
            }
        }
        _ => unknown_method(request),
    }
}
