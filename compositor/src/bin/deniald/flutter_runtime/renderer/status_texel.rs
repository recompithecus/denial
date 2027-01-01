//! One texel of a client image, drawn into a small target and read back.
//!
//! The draw samples the image as the shell does, through the scanout copy's
//! program, so it takes any layout and external textures. A readback straight
//! from the client's buffer would go through the driver's copy engine
//! instead, which faults on some Adrenos (`copy_to_scanout`). The caller reads
//! the target only after a fence that follows the draw has signalled, so the
//! read has nothing to wait for.

use super::*;
use gl_resources::copy_to_bound_framebuffer;

/// The texel the engine repeats behind the status bar, from the image's top
/// left corner.
const TEXEL: i32 = 5;
/// The target holds the image's corner up to that texel, unscaled.
const SIDE: i32 = TEXEL + 1;

#[derive(Clone, Copy, Debug)]
pub(super) struct StatusTexel {
    texture: u32,
    framebuffer: u32,
}

/// Straight ARGB of a premultiplied RGBA pixel.
fn straight_argb([red, green, blue, alpha]: [u8; 4]) -> u32 {
    let straight = |channel: u8| match u32::from(alpha) {
        0 => 0,
        alpha => ((u32::from(channel) * 255 + alpha / 2) / alpha).min(255),
    };
    u32::from(alpha) << 24 | straight(red) << 16 | straight(green) << 8 | straight(blue)
}

/// The first error the context holds; the rest are dropped.
fn take_error(gl: GlApi) -> Result<(), u32> {
    let mut first = Ok(());
    for _ in 0..8 {
        // SAFETY: every caller has the owning context current.
        let error = unsafe { (gl.get_error)() };
        if error == gl::NO_ERROR {
            break;
        }
        first = first.and(Err(error));
    }
    first
}

impl StatusTexel {
    pub(super) fn covers(size: PixelSize) -> bool {
        size.width >= SIDE as u32 && size.height >= SIDE as u32
    }

    /// The context that will draw and read must be current.
    pub(super) fn new(gl: GlApi) -> Result<Self, u32> {
        let mut target = Self {
            texture: 0,
            framebuffer: 0,
        };
        let (mut previous_texture, mut previous_framebuffer) = (0, 0);
        let _ = take_error(gl);
        // SAFETY: the context is current and no pixels are read.
        let complete = unsafe {
            (gl.get_integer_v)(gl::TEXTURE_BINDING_2D, &mut previous_texture);
            (gl.get_integer_v)(gl::DRAW_FRAMEBUFFER_BINDING, &mut previous_framebuffer);
            (gl.gen_textures)(1, &mut target.texture);
            (gl.bind_texture)(gl::TEXTURE_2D, target.texture);
            for (name, value) in [
                (gl::TEXTURE_MIN_FILTER, gl::NEAREST),
                (gl::TEXTURE_MAG_FILTER, gl::NEAREST),
            ] {
                (gl.tex_parameter_i)(gl::TEXTURE_2D, name, value as i32);
            }
            (gl.tex_image_2d)(
                gl::TEXTURE_2D,
                0,
                gl::RGBA8 as i32,
                SIDE,
                SIDE,
                0,
                gl::RGBA,
                gl::UNSIGNED_BYTE,
                ptr::null(),
            );
            (gl.gen_framebuffers)(1, &mut target.framebuffer);
            (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, target.framebuffer);
            (gl.framebuffer_texture_2d)(
                gl::DRAW_FRAMEBUFFER,
                gl::COLOR_ATTACHMENT0,
                gl::TEXTURE_2D,
                target.texture,
                0,
            );
            let status = (gl.check_framebuffer_status)(gl::DRAW_FRAMEBUFFER);
            (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, previous_framebuffer as u32);
            (gl.bind_texture)(gl::TEXTURE_2D, previous_texture as u32);
            status == gl::FRAMEBUFFER_COMPLETE
        };
        let made = take_error(gl);
        if !complete || made.is_err() {
            target.destroy(gl);
            return Err(made.err().unwrap_or(gl::INVALID_FRAMEBUFFER_OPERATION));
        }
        Ok(target)
    }

    /// Draws the texel of the texture `source` of `size`. `shader_blit` is the
    /// copy program for the kind of texture it is.
    pub(super) fn draw(
        self,
        gl: GlApi,
        shader_blit: ShaderBlit,
        source: u32,
        size: PixelSize,
    ) -> Result<(), u32> {
        let mut previous = 0;
        // SAFETY: the owning context is current and holds the framebuffer.
        unsafe {
            (gl.get_integer_v)(gl::DRAW_FRAMEBUFFER_BINDING, &mut previous);
            (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, self.framebuffer);
        }
        // The copy maps the image to a viewport of its own size. The target is
        // smaller, so the scissored pixel is that texel, unfiltered.
        let drawn = copy_to_bound_framebuffer(
            gl,
            source,
            size,
            shader_blit,
            CopyColor {
                look: 0,
                alpha: 0,
                convert: None,
                gamut: None,
                pq_white: 0.0,
            },
            Some(&[[TEXEL, TEXEL, 1, 1]]),
            true,
        );
        // SAFETY: the same context is current.
        unsafe { (gl.bind_framebuffer)(gl::DRAW_FRAMEBUFFER, previous as u32) };
        drawn
    }

    /// The drawn texel as straight ARGB. Waits for the GPU unless the draw is
    /// known to be done.
    pub(super) fn read(self, gl: GlApi) -> Result<u32, u32> {
        let mut pixel = [0_u8; 4];
        let (mut framebuffer, mut pack_buffer) = (0, 0);
        let _ = take_error(gl);
        // SAFETY: the owning context is current; without a pack buffer the
        // driver writes one RGBA pixel into `pixel`.
        unsafe {
            (gl.get_integer_v)(gl::READ_FRAMEBUFFER_BINDING, &mut framebuffer);
            (gl.get_integer_v)(gl::PIXEL_PACK_BUFFER_BINDING, &mut pack_buffer);
            (gl.bind_framebuffer)(gl::READ_FRAMEBUFFER, self.framebuffer);
            (gl.bind_buffer)(gl::PIXEL_PACK_BUFFER, 0);
            (gl.read_pixels)(
                TEXEL,
                TEXEL,
                1,
                1,
                gl::RGBA,
                gl::UNSIGNED_BYTE,
                pixel.as_mut_ptr().cast(),
            );
            (gl.bind_buffer)(gl::PIXEL_PACK_BUFFER, pack_buffer as u32);
            (gl.bind_framebuffer)(gl::READ_FRAMEBUFFER, framebuffer as u32);
        }
        take_error(gl).map(|()| straight_argb(pixel))
    }

    pub(super) fn destroy(self, gl: GlApi) {
        // SAFETY: the owning context is current and made both names once.
        unsafe {
            if self.framebuffer != 0 {
                (gl.delete_framebuffers)(1, &self.framebuffer);
            }
            if self.texture != 0 {
                (gl.delete_textures)(1, &self.texture);
            }
        }
    }
}

#[cfg(test)]
#[path = "status_texel/tests.rs"]
mod tests;
