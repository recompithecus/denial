//! The handler's side of layered output rotations: each view's animation,
//! the snapshot of the frame it showed before, and the pass that draws the
//! layers over every frame it presents until the animation ends.

use super::*;

/// One view's animation. The platform thread starts and ends it; the raster
/// thread draws it.
struct ViewRotation {
    rotation: LayeredRotation,
    /// `None` while the snapshot holds for the windows to resize.
    started_at: Option<Instant>,
    /// Frames presented since the animation began.
    presented: u32,
    /// The frame on screen when the animation began. `None` once taken means
    /// none could be taken, and the view shows its frames unchanged.
    snapshot: Option<Option<LayerImage>>,
    /// The frame Flutter just drew, which the pass samples while it draws
    /// over it.
    live: Option<LayerImage>,
}

#[derive(Default)]
pub(super) struct LayeredRotations {
    views: HashMap<i64, ViewRotation>,
    /// The framebuffer each view presented last: what it shows now.
    presented: HashMap<i64, u32>,
    program: Option<LayerProgram>,
    /// Images of ended animations, deleted with the render context current.
    retired: Vec<LayerImage>,
}

impl LayeredRotations {
    fn retire(&mut self, view: ViewRotation) {
        self.retired
            .extend(view.snapshot.flatten().into_iter().chain(view.live));
    }
}

impl FlutterGlHandler {
    /// Whether the pass can draw over `view_id`'s frames: GLES draws them
    /// into buffers it can also sample, with no transfer to another GPU.
    pub(in crate::flutter_runtime) fn layered_rotation_supported(&self, view_id: i64) -> bool {
        self.scene_composer.is_none()
            && lock(&self.shader_blit).is_some()
            && self
                .target_info
                .iter()
                .any(|target| target.render_view_id.get() == view_id)
            && self
                .target_info
                .iter()
                .filter(|target| target.render_view_id.get() == view_id)
                .all(|target| !target.has_transfer)
    }

    /// Covers `view_id` with the frame it shows now until the animation
    /// starts.
    pub(in crate::flutter_runtime) fn begin_layered_rotation(
        &self,
        view_id: i64,
        rotation: LayeredRotation,
    ) {
        let mut state = lock(&self.layered_rotations);
        let view = ViewRotation {
            rotation,
            started_at: None,
            presented: 0,
            snapshot: None,
            live: None,
        };
        if let Some(previous) = state.views.insert(view_id, view) {
            state.retire(previous);
        }
    }

    /// Frames every animated view has presented since it began.
    pub(in crate::flutter_runtime) fn layered_rotation_frames(&self) -> u32 {
        let state = lock(&self.layered_rotations);
        state
            .views
            .values()
            .map(|view| view.presented)
            .min()
            .unwrap_or(0)
    }

    pub(in crate::flutter_runtime) fn start_layered_rotations(&self, now: Instant) {
        for view in lock(&self.layered_rotations).views.values_mut() {
            view.started_at.get_or_insert(now);
        }
    }

    pub(in crate::flutter_runtime) fn end_layered_rotations(&self) {
        let mut state = lock(&self.layered_rotations);
        let views = std::mem::take(&mut state.views);
        for view in views.into_values() {
            state.retire(view);
        }
    }

    /// The view shows something other than its last Flutter frame, such as
    /// a client buffer scanned out directly: that frame is no snapshot.
    pub(in crate::flutter_runtime) fn forget_presented_frame(&self, view_id: i64) {
        lock(&self.layered_rotations).presented.remove(&view_id);
    }

    pub(super) fn destroy_layered_rotations(&self, gl: GlApi) {
        let mut state = lock(&self.layered_rotations);
        let views = std::mem::take(&mut state.views);
        for view in views.into_values() {
            state.retire(view);
        }
        for image in state.retired.drain(..) {
            delete_layer_image(gl, image);
        }
        if let Some(program) = state.program.take() {
            delete_layer_program(gl, program);
        }
    }

    /// Draws `view_id`'s animation over the frame Flutter just drew into
    /// `framebuffer`. When it drew, the whole buffer changed: the damage it
    /// returns.
    pub(super) fn draw_layered_rotation(
        &self,
        view_id: i64,
        framebuffer: u32,
        target: Option<&GlTargetInfo>,
    ) -> Option<[sys::FlutterRect; 1]> {
        let target = target.filter(|_| self.scene_composer.is_none())?;
        if !self.draw_layers_over(view_id, framebuffer) {
            return None;
        }
        Some([sys::FlutterRect {
            left: 0.0,
            top: 0.0,
            right: f64::from(target.size.width),
            bottom: f64::from(target.size.height),
        }])
    }

    fn draw_layers_over(&self, view_id: i64, framebuffer: u32) -> bool {
        let mut state = lock(&self.layered_rotations);
        let previous = state.presented.insert(view_id, framebuffer);
        if state.views.is_empty() && state.retired.is_empty() {
            return false;
        }
        let Some(gl) = self.loaded_gl() else {
            return false;
        };
        let LayeredRotations {
            views,
            program,
            retired,
            ..
        } = &mut *state;
        for image in retired.drain(..) {
            delete_layer_image(gl, image);
        }
        let Some(view) = views.get_mut(&view_id) else {
            return false;
        };
        view.presented = view.presented.saturating_add(1);
        let sample = match view.started_at {
            Some(started_at) => view.rotation.sample(started_at.elapsed()),
            None => view.rotation.held(),
        };
        if sample.complete || matches!(view.snapshot, Some(None)) {
            return false;
        }
        let Some(shader_blit) = *lock(&self.shader_blit) else {
            return false;
        };
        let (current, previous) = {
            let mut targets = lock(&self.targets);
            let previous = previous
                .filter(|&previous| previous != framebuffer)
                .and_then(|previous| {
                    targets
                        .iter()
                        .find(|target| target.render_framebuffer == previous)
                        .map(|target| target.scanout_texture)
                });
            let Some(current) = targets
                .iter_mut()
                .find(|target| target.render_framebuffer == framebuffer && target.gl_backed)
            else {
                return false;
            };
            // The next copy into this scanout buffer redraws all of it.
            current.copied = None;
            (*current, previous)
        };
        let program = match program {
            Some(program) => *program,
            None => match create_layer_program(gl) {
                Ok(created) => *program.insert(created),
                Err(error) => {
                    error!(%error, "could not create the rotation layer shader");
                    view.snapshot = Some(None);
                    return false;
                }
            },
        };
        let copy = |image: Option<LayerImage>, source: u32| -> Option<LayerImage> {
            let image = match image {
                Some(image) => image,
                None => create_layer_image(gl, current.size, current.gl_format).ok()?,
            };
            match copy_to_scanout(
                gl,
                source,
                image.framebuffer,
                current.size,
                shader_blit,
                CopyColor::default(),
                None,
            ) {
                Ok(()) => Some(image),
                Err(error) => {
                    delete_layer_image(gl, image);
                    error!(
                        error = format_args!("{error:#x}"),
                        "could not copy a rotation layer"
                    );
                    None
                }
            }
        };
        if view.snapshot.is_none() {
            let snapshot = previous.and_then(|texture| copy(None, texture));
            if snapshot.is_none() {
                warn!(
                    view_id,
                    "no frame to keep for the rotation; it shows at once"
                );
            }
            view.snapshot = Some(snapshot);
        }
        let Some(Some(snapshot)) = view.snapshot else {
            return false;
        };
        if sample.new.opacity > 0.0 {
            view.live = copy(view.live.take(), current.scanout_texture);
        }
        let (width, height) = (
            f64::from(current.size.width),
            f64::from(current.size.height),
        );
        let layer = |texture: Option<LayerImage>, layer: RotationLayer| DrawnLayer {
            texture: texture.map_or(0, |image| image.texture),
            panel_to_layer: panel_to_layer(layer.angle, width, height),
            opacity: layer.opacity as f32,
        };
        if let Err(error) = draw_layers(
            gl,
            program,
            current.scanout_framebuffer,
            current.size,
            layer(view.live, sample.new),
            layer(Some(snapshot), sample.old),
        ) {
            error!(
                error = format_args!("{error:#x}"),
                "could not draw the rotation layers"
            );
        }
        true
    }
}
