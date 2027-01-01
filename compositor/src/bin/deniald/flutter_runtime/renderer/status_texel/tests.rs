use super::*;

#[test]
fn a_premultiplied_pixel_becomes_straight_argb() {
    assert_eq!(straight_argb([0x1a, 0x19, 0x17, 0xff]), 0xff1a_1917);
    assert_eq!(straight_argb([0x40, 0x20, 0x00, 0x80]), 0x8080_4000);
    assert_eq!(straight_argb([0; 4]), 0);
}

#[test]
fn an_image_without_the_texel_is_refused() {
    assert!(StatusTexel::covers(PixelSize::new(6, 6)));
    assert!(!StatusTexel::covers(PixelSize::new(5, 6)));
    assert!(!StatusTexel::covers(PixelSize::new(1, 1)));
}

/// Draws and reads the texel of a dark and a light image with one odd texel
/// each, checks the GLES state around it, and prints what it costs. Needs a
/// render node: `DENIAL_STATUS_TEST_NODE` (default /dev/dri/renderD128).
/// `cargo test --features flutter --bin deniald status_texel -- --ignored --nocapture`
#[test]
#[ignore = "needs a render node"]
fn the_gpu_draws_and_reads_the_one_texel() {
    let path = std::env::var("DENIAL_STATUS_TEST_NODE")
        .unwrap_or_else(|_| "/dev/dri/renderD128".to_owned());
    let node = std::fs::OpenOptions::new()
        .read(true)
        .write(true)
        .open(&path)
        .unwrap_or_else(|error| panic!("{path}: {error}"));
    let gbm =
        smithay::backend::allocator::gbm::GbmDevice::new(smithay::backend::drm::DrmDeviceFd::new(
            smithay::utils::DeviceFd::from(OwnedFd::from(node)),
        ))
        .expect("GBM device");
    // SAFETY: the display keeps its own handle to the GBM device.
    let display =
        unsafe { smithay::backend::egl::EGLDisplay::new(gbm.clone()) }.expect("EGL display");
    let context = EGLContext::new(&display).expect("EGL context");
    // SAFETY: only this thread uses the context.
    unsafe { context.make_current() }.expect("surfaceless context");
    let gl = GlApi::load().expect("GLES procs");
    let shader_blit = create_shader_blit(gl).expect("copy program");
    let texel = StatusTexel::new(gl).expect("target");

    let size = PixelSize::new(1216, 2592);
    let (mut submit, mut read) = (Vec::new(), Vec::new());
    for color in [[0x1a, 0x19, 0x17, 0xff], [0xfa, 0xfa, 0xfa, 0xff]] {
        // Every other texel is another colour, its neighbours included.
        let mut pixels = [0x80, 0x00, 0x80, 0xff].repeat((size.width * size.height) as usize);
        let at = ((TEXEL as u32 * size.width + TEXEL as u32) * 4) as usize;
        pixels[at..at + 4].copy_from_slice(&color);
        let mut source = 0;
        // SAFETY: the context is current and `pixels` holds the whole image.
        unsafe {
            (gl.gen_textures)(1, &mut source);
            (gl.bind_texture)(gl::TEXTURE_2D, source);
            for name in [gl::TEXTURE_MIN_FILTER, gl::TEXTURE_MAG_FILTER] {
                (gl.tex_parameter_i)(gl::TEXTURE_2D, name, gl::LINEAR as i32);
            }
            (gl.tex_image_2d)(
                gl::TEXTURE_2D,
                0,
                gl::RGBA8 as i32,
                size.width as i32,
                size.height as i32,
                0,
                gl::RGBA,
                gl::UNSIGNED_BYTE,
                pixels.as_ptr().cast(),
            );
            (gl.viewport)(1, 2, 3, 4);
            (gl.enable)(gl::BLEND);
            (gl.finish)();
        }
        for _ in 0..200 {
            let started = Instant::now();
            texel.draw(gl, shader_blit, source, size).expect("draw");
            let fence = EGLFence::create(&display).expect("fence");
            // SAFETY: the context is current.
            unsafe { (gl.flush)() };
            let fence = fence.export().expect("native fence");
            submit.push(started.elapsed());
            denial_stagecraft::wait_completion(&fence);
            let started = Instant::now();
            let argb = texel.read(gl).expect("read");
            read.push(started.elapsed());
            let [red, green, blue, alpha] = color;
            assert_eq!(argb, u32::from_be_bytes([alpha, red, green, blue]));
        }
        let (mut viewport, mut bound, mut framebuffer) = ([0; 4], 0, 0);
        // SAFETY: the context is current; the outputs have the queried sizes.
        unsafe {
            (gl.get_integer_v)(gl::VIEWPORT, viewport.as_mut_ptr());
            (gl.get_integer_v)(gl::TEXTURE_BINDING_2D, &mut bound);
            (gl.get_integer_v)(gl::DRAW_FRAMEBUFFER_BINDING, &mut framebuffer);
            assert_eq!((gl.is_enabled)(gl::BLEND), gl::TRUE);
            assert_eq!((gl.is_enabled)(gl::SCISSOR_TEST), gl::FALSE);
            assert_eq!((gl.get_error)(), gl::NO_ERROR);
            (gl.delete_textures)(1, &source);
        }
        assert_eq!(
            (viewport, bound as u32, framebuffer),
            ([1, 2, 3, 4], source, 0)
        );
    }
    texel.destroy(gl);
    for (name, mut times) in [("submit", submit), ("read", read)] {
        times.sort_unstable();
        println!(
            "status texel {name}: median {:?}, p99 {:?}, max {:?}, n {}",
            times[times.len() / 2],
            times[times.len() * 99 / 100],
            times[times.len() - 1],
            times.len()
        );
    }
}
