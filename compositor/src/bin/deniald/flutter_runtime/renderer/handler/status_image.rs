//! The raster thread's side of `status_ink.rs`: draws the texel under the
//! status bar out of the image a window shows, and reads it once the GPU is
//! done. Runs between frames, as a render thread task.

use super::*;
use crate::flutter_runtime::status_ink::StatusSample;
use status_texel::StatusTexel;
use std::hash::{DefaultHasher, Hasher};

#[derive(Default)]
pub(super) struct StatusImage {
    texel: Option<StatusTexel>,
    /// Signals once the texel is drawn.
    fence: Option<OwnedFd>,
    sample: Option<StatusSample>,
}

impl FlutterGlHandler {
    /// Whether the status bar needs its colour from here: Stagecraft answers
    /// the shell's backdrop samples itself.
    pub(in crate::flutter_runtime) fn reads_status_texel(&self) -> bool {
        self.scene_composer.is_none()
    }

    /// Names what `texture_id` shows now: another value once a buffer of it
    /// changed or was drawn. `None` before its first draw.
    pub(in crate::flutter_runtime) fn image_version(&self, texture_id: i64) -> Option<u64> {
        let layers = self.native_layer_textures(texture_id);
        let layers = layers
            .as_deref()
            .unwrap_or(std::slice::from_ref(&texture_id));
        let sources = lock(&self.external_texture_sources);
        let mut hasher = DefaultHasher::new();
        let mut drawn = false;
        for layer in layers {
            let Some(slot) = sources.get(layer) else {
                continue;
            };
            let Some(source) = &slot.current else {
                continue;
            };
            drawn |= slot.current_sampled;
            (layer, source.generation(), slot.current_sampled).hash(&mut hasher);
        }
        drawn.then(|| hasher.finish())
    }

    pub(in crate::flutter_runtime) fn take_status_sample(&self) -> Option<StatusSample> {
        lock(&self.status_image).sample.take()
    }

    pub(in crate::flutter_runtime) fn draw_status_texel(&self, texture_id: i64) {
        self.with_render_context(|| {
            let (fence, sample) = match self.submit_status_texel(texture_id) {
                Ok(fence) => (Some(fence), None),
                Err(reason) => {
                    debug!(texture_id, reason, "no colour for the status bar");
                    (None, Some(StatusSample::Read(None)))
                }
            };
            let mut state = lock(&self.status_image);
            state.fence = fence;
            state.sample = sample;
        });
    }

    pub(in crate::flutter_runtime) fn read_status_texel(&self) {
        self.with_render_context(|| {
            let mut state = lock(&self.status_image);
            let Some(fence) = state.fence.take() else {
                return;
            };
            if !stagecraft::signalled(&fence) {
                state.fence = Some(fence);
                state.sample = Some(StatusSample::Pending);
                return;
            }
            let color = match (self.loaded_gl(), state.texel) {
                (Some(gl), Some(texel)) => texel.read(gl).ok(),
                _ => None,
            };
            state.sample = Some(StatusSample::Read(color));
        });
    }

    /// Runs `work` with the raster context current and wakes the event loop
    /// for its answer.
    fn with_render_context(&self, work: impl FnOnce()) {
        if self.shutdown_started.load(Ordering::Acquire) {
            return;
        }
        let bound = !lock(&self.render_context).is_current();
        if self.ensure_render_context_current() {
            work();
            if bound {
                lock(&self.render_context).clear_current();
            }
        } else {
            lock(&self.status_image).sample = Some(StatusSample::Read(None));
        }
        self.notify_frame_ready();
    }

    /// The image Flutter last drew for `texture_id`. Never merges a window or
    /// waits for a client.
    fn drawn_image(&self, texture_id: i64) -> Option<PreparedExternalTexture> {
        let prepared = if self.uses_native_window_texture(texture_id) {
            self.drawn_native_image(texture_id)?
        } else {
            self.drawn_source_image(texture_id, texture_id)?
        };
        Some(self.grade_external_texture(prepared))
    }

    /// The current buffer of `source_id` as the image of `texture_id`, once
    /// Flutter drew it: its producer is done with it.
    pub(super) fn drawn_source_image(
        &self,
        texture_id: i64,
        source_id: i64,
    ) -> Option<PreparedExternalTexture> {
        let source = lock(&self.external_texture_sources)
            .get(&source_id)
            .filter(|slot| slot.current_sampled)?
            .current
            .clone()?;
        let mut prepared = self.prepare_source_with_gl(source_id, source)?;
        prepared.texture_id = texture_id;
        Some(prepared)
    }

    /// Draws the texel and returns the fence that follows it. The client's
    /// buffer is held until that fence, like any other sampled buffer.
    fn submit_status_texel(&self, texture_id: i64) -> Result<OwnedFd, &'static str> {
        let gl = self.ensure_gl().map_err(|_| "no GLES procs")?;
        let mut previous_texture = 0;
        // SAFETY: the render context is current.
        unsafe { (gl.get_integer_v)(gl::TEXTURE_BINDING_2D, &mut previous_texture) };
        let image = self.drawn_image(texture_id);
        // An import leaves its texture bound.
        // SAFETY: as above; the name was queried from this context.
        unsafe { (gl.bind_texture)(gl::TEXTURE_2D, previous_texture as u32) };
        let image = image.ok_or("the window shows no drawn image")?;
        let size = PixelSize {
            width: u32::try_from(image.width).unwrap_or(0),
            height: u32::try_from(image.height).unwrap_or(0),
        };
        if !StatusTexel::covers(size) {
            return Err("the image is too small");
        }
        let shader_blit = if image.external {
            self.external_shader_blit()
        } else {
            self.ensure_shader_blit()
        }
        .map_err(|_| "no copy program")?;
        let texel = {
            let mut state = lock(&self.status_image);
            match state.texel {
                Some(texel) => texel,
                None => *state
                    .texel
                    .insert(StatusTexel::new(gl).map_err(|_| "no target")?),
            }
        };
        let drawn = texel.draw(gl, shader_blit, image.name, size);
        let fence = {
            let context = lock(&self.render_context);
            EGLFence::create(context.display()).ok()
        }
        .and_then(|fence| {
            // SAFETY: the render context is current.
            unsafe { (gl.flush)() };
            fence.export().ok()
        });
        if fence.is_none() {
            self.gles_finish();
        }
        let release = fence.as_ref().and_then(|fence| fence.try_clone().ok());
        if release.is_none() && fence.is_some() {
            self.gles_finish();
        }
        if let Some(buffer) = image.sampled_buffer {
            self.publish_sampled_buffer_release(
                release,
                Some(SampledBufferHoldBatch {
                    holds: Some(vec![SampledBufferHold {
                        texture_id,
                        generation: image.source_generation,
                        _buffer_guard: buffer,
                    }]),
                    pool: Arc::downgrade(&self.sampled_buffer_batch_pool),
                }),
            );
        }
        drawn.map_err(|_| "the draw failed")?;
        fence.ok_or("no fence")
    }

    /// The render context is current.
    pub(super) fn destroy_status_image(&self, gl: GlApi) {
        if let Some(texel) = mem::take(&mut *lock(&self.status_image)).texel {
            texel.destroy(gl);
        }
    }
}
