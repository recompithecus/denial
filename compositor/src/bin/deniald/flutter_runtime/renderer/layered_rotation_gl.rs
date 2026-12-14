//! GLES side of layered output rotations: the layers' images and the pass
//! that draws them over a presented frame, before it is scanned out.

use super::*;
use gl_resources::{SCANOUT_VERTEX_SHADER, compile_shader, program_info_log};

/// Each pixel shows the old frame's snapshot over the new frame, each turned
/// and faded, over black. A layer's edge is antialiased over one pixel.
const LAYERS_FRAGMENT_SHADER: &[u8] = b"#version 300 es\n\
precision highp float;\n\
uniform sampler2D new_layer;\n\
uniform sampler2D old_layer;\n\
uniform mat3 new_from_panel;\n\
uniform mat3 old_from_panel;\n\
uniform float new_opacity;\n\
uniform float old_opacity;\n\
out vec4 fragment_color;\n\
float coverage(vec2 coordinate, vec2 size) {\n\
    vec2 inside = min(coordinate, 1.0 - coordinate) * size;\n\
    return clamp(min(inside.x, inside.y) + 0.5, 0.0, 1.0);\n\
}\n\
void main() {\n\
    vec3 panel = vec3(gl_FragCoord.xy, 1.0);\n\
    vec2 new_coordinate = (new_from_panel * panel).xy;\n\
    vec2 old_coordinate = (old_from_panel * panel).xy;\n\
    float new_alpha = new_opacity * coverage(new_coordinate, vec2(textureSize(new_layer, 0)));\n\
    float old_alpha = old_opacity * coverage(old_coordinate, vec2(textureSize(old_layer, 0)));\n\
    vec3 color = texture(new_layer, new_coordinate).rgb * new_alpha;\n\
    color = mix(color, texture(old_layer, old_coordinate).rgb, old_alpha);\n\
    fragment_color = vec4(color, 1.0);\n\
}\n\0";

#[derive(Clone, Copy, Debug)]
pub(super) struct LayerProgram {
    program: u32,
    new_from_panel: i32,
    old_from_panel: i32,
    new_opacity: i32,
    old_opacity: i32,
}

pub(super) fn create_layer_program(gl: GlApi) -> Result<LayerProgram, Box<dyn Error>> {
    let vertex = compile_shader(gl, gl::VERTEX_SHADER, SCANOUT_VERTEX_SHADER)?;
    let fragment = match compile_shader(gl, gl::FRAGMENT_SHADER, LAYERS_FRAGMENT_SHADER) {
        Ok(fragment) => fragment,
        Err(error) => {
            // SAFETY: `vertex` was created in the current context above.
            unsafe { (gl.delete_shader)(vertex) };
            return Err(error);
        }
    };
    // SAFETY: a compatible GLES context is current and both shaders are live
    // until they are deleted after the link attempt.
    let program = unsafe {
        let program = (gl.create_program)();
        if program != 0 {
            (gl.attach_shader)(program, vertex);
            (gl.attach_shader)(program, fragment);
            (gl.link_program)(program);
        }
        (gl.delete_shader)(vertex);
        (gl.delete_shader)(fragment);
        program
    };
    if program == 0 {
        return Err("could not allocate the rotation layer shader program".into());
    }
    let mut linked = 0;
    // SAFETY: `program` is a live program in the current GLES context.
    unsafe { (gl.get_program_iv)(program, gl::LINK_STATUS, &mut linked) };
    let uniforms = [
        c"new_layer",
        c"old_layer",
        c"new_from_panel",
        c"old_from_panel",
        c"new_opacity",
        c"old_opacity",
    ]
    .map(|name| {
        // SAFETY: the names are NUL-terminated and the program is live.
        unsafe { (gl.get_uniform_location)(program, name.as_ptr()) }
    });
    if linked == 0 || uniforms.contains(&-1) {
        let log = program_info_log(gl, program);
        // SAFETY: the failed program remains live until this deletion.
        unsafe { (gl.delete_program)(program) };
        return Err(format!("could not link the rotation layer shader: {log}").into());
    }
    let [
        new_layer,
        old_layer,
        new_from_panel,
        old_from_panel,
        new_opacity,
        old_opacity,
    ] = uniforms;
    // SAFETY: the program is linked and its sampler locations were checked.
    unsafe {
        let mut previous_program = 0;
        (gl.get_integer_v)(gl::CURRENT_PROGRAM, &mut previous_program);
        (gl.use_program)(program);
        (gl.uniform_1i)(new_layer, 0);
        (gl.uniform_1i)(old_layer, 1);
        (gl.use_program)(previous_program as u32);
    }
    Ok(LayerProgram {
        program,
        new_from_panel,
        old_from_panel,
        new_opacity,
        old_opacity,
    })
}

pub(super) fn delete_layer_program(gl: GlApi, program: LayerProgram) {
    // SAFETY: the program was created in this context, which is current.
    unsafe { (gl.delete_program)(program.program) };
}

/// A panel-sized copy of a frame, which the layer pass samples.
#[derive(Clone, Copy, Debug)]
pub(super) struct LayerImage {
    pub(super) texture: u32,
    pub(super) framebuffer: u32,
}

/// Storage of the output's own precision: `gl_format` is what its targets
/// render.
pub(super) fn create_layer_image(
    gl: GlApi,
    size: PixelSize,
    gl_format: u32,
) -> Result<LayerImage, u32> {
    let (format, kind) = match gl_format {
        gl::RGB10_A2 => (gl::RGBA, gl::UNSIGNED_INT_2_10_10_10_REV),
        gl::RGBA16F => (gl::RGBA, gl::HALF_FLOAT),
        _ => (gl::RGBA, gl::UNSIGNED_BYTE),
    };
    let mut image = LayerImage {
        texture: 0,
        framebuffer: 0,
    };
    // SAFETY: the render context is current and the out pointers are live.
    let (error, status) = unsafe {
        let _ = (gl.get_error)();
        let mut previous_texture = 0;
        let mut previous_framebuffer = 0;
        (gl.get_integer_v)(gl::TEXTURE_BINDING_2D, &mut previous_texture);
        (gl.get_integer_v)(gl::DRAW_FRAMEBUFFER_BINDING, &mut previous_framebuffer);
        (gl.gen_textures)(1, &mut image.texture);
        (gl.bind_texture)(gl::TEXTURE_2D, image.texture);
        for (parameter, value) in [
            (gl::TEXTURE_MIN_FILTER, gl::LINEAR),
            (gl::TEXTURE_MAG_FILTER, gl::LINEAR),
            (gl::TEXTURE_WRAP_S, gl::CLAMP_TO_EDGE),
            (gl::TEXTURE_WRAP_T, gl::CLAMP_TO_EDGE),
        ] {
            (gl.tex_parameter_i)(gl::TEXTURE_2D, parameter, value as i32);
        }
        (gl.tex_image_2d)(
            gl::TEXTURE_2D,
            0,
            gl_format as i32,
            size.width as i32,
            size.height as i32,
            0,
            format,
            kind,
            ptr::null(),
        );
        (gl.gen_framebuffers)(1, &mut image.framebuffer);
        (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, image.framebuffer);
        (gl.framebuffer_texture_2d)(
            gl::DRAW_FRAMEBUFFER,
            gl::COLOR_ATTACHMENT0,
            gl::TEXTURE_2D,
            image.texture,
            0,
        );
        let status = (gl.check_framebuffer_status)(gl::DRAW_FRAMEBUFFER);
        (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, previous_framebuffer as u32);
        (gl.bind_texture)(gl::TEXTURE_2D, previous_texture as u32);
        ((gl.get_error)(), status)
    };
    if error != gl::NO_ERROR || status != gl::FRAMEBUFFER_COMPLETE {
        delete_layer_image(gl, image);
        return Err(if error != gl::NO_ERROR { error } else { status });
    }
    Ok(image)
}

pub(super) fn delete_layer_image(gl: GlApi, image: LayerImage) {
    // SAFETY: both names were made in this context, which is current; zero
    // names are ignored.
    unsafe {
        (gl.delete_framebuffers)(1, &image.framebuffer);
        (gl.delete_textures)(1, &image.texture);
    }
}

/// One layer to draw: `texture` 0 draws nothing.
#[derive(Clone, Copy, Debug)]
pub(super) struct DrawnLayer {
    pub(super) texture: u32,
    pub(super) panel_to_layer: [f32; 9],
    pub(super) opacity: f32,
}

/// Draws both layers over all of `framebuffer`, keeping the GLES state the
/// renderer caches across frames.
pub(super) fn draw_layers(
    gl: GlApi,
    program: LayerProgram,
    framebuffer: u32,
    size: PixelSize,
    new: DrawnLayer,
    old: DrawnLayer,
) -> Result<(), u32> {
    let capabilities = [
        gl::BLEND,
        gl::CULL_FACE,
        gl::DEPTH_TEST,
        gl::SCISSOR_TEST,
        gl::STENCIL_TEST,
    ];
    let mut framebuffer_binding = 0;
    let mut program_binding = 0;
    let mut active_texture = 0;
    let mut textures = [0; 2];
    let mut viewport = [0; 4];
    let mut color_mask = [gl::FALSE; 4];
    let mut enabled = [false; 5];
    // SAFETY: the render context is current, every name is live, and every
    // out pointer is a live local.
    unsafe {
        for _ in 0..8 {
            if (gl.get_error)() == gl::NO_ERROR {
                break;
            }
        }
        (gl.get_integer_v)(gl::DRAW_FRAMEBUFFER_BINDING, &mut framebuffer_binding);
        (gl.get_integer_v)(gl::CURRENT_PROGRAM, &mut program_binding);
        (gl.get_integer_v)(gl::ACTIVE_TEXTURE, &mut active_texture);
        (gl.get_integer_v)(gl::VIEWPORT, viewport.as_mut_ptr());
        (gl.get_boolean_v)(gl::COLOR_WRITEMASK, color_mask.as_mut_ptr());
        for (saved, capability) in enabled.iter_mut().zip(capabilities) {
            *saved = (gl.is_enabled)(capability) == gl::TRUE;
            (gl.disable)(capability);
        }
        for (unit, (saved, layer)) in textures.iter_mut().zip([new, old]).enumerate() {
            (gl.active_texture)(gl::TEXTURE0 + unit as u32);
            (gl.get_integer_v)(gl::TEXTURE_BINDING_2D, saved);
            (gl.bind_texture)(gl::TEXTURE_2D, layer.texture);
        }
        (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, framebuffer);
        (gl.viewport)(0, 0, size.width as i32, size.height as i32);
        (gl.color_mask)(gl::TRUE, gl::TRUE, gl::TRUE, gl::TRUE);
        (gl.use_program)(program.program);
        for (from_panel, opacity, layer) in [
            (program.new_from_panel, program.new_opacity, new),
            (program.old_from_panel, program.old_opacity, old),
        ] {
            (gl.uniform_matrix_3fv)(from_panel, 1, gl::FALSE, layer.panel_to_layer.as_ptr());
            (gl.uniform_1f)(
                opacity,
                if layer.texture == 0 {
                    0.0
                } else {
                    layer.opacity
                },
            );
        }
        (gl.draw_arrays)(gl::TRIANGLES, 0, 3);
    }
    // SAFETY: the same context is current.
    let draw_error = unsafe { (gl.get_error)() };
    // SAFETY: every value was queried from this context above.
    unsafe {
        (gl.use_program)(program_binding as u32);
        for (unit, texture) in textures.into_iter().enumerate().rev() {
            (gl.active_texture)(gl::TEXTURE0 + unit as u32);
            (gl.bind_texture)(gl::TEXTURE_2D, texture as u32);
        }
        (gl.active_texture)(active_texture as u32);
        (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, framebuffer_binding as u32);
        (gl.viewport)(viewport[0], viewport[1], viewport[2], viewport[3]);
        (gl.color_mask)(color_mask[0], color_mask[1], color_mask[2], color_mask[3]);
        for (enabled, capability) in enabled.into_iter().zip(capabilities) {
            if enabled {
                (gl.enable)(capability);
            }
        }
    }
    if draw_error == gl::NO_ERROR {
        Ok(())
    } else {
        Err(draw_error)
    }
}
