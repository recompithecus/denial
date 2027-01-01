# Screenshots and screen sharing

Denial advertises `ext-output-image-capture-source-v1` and
`ext-foreign-toplevel-image-capture-source-v1` together with
`ext-image-copy-capture-v1`. The matching `ext-foreign-toplevel-list-v1`
global enumerates mapped native Wayland and managed X11 toplevels and publishes
their title and application ID. Denial also retains
`zwlr-screencopy-unstable-v1` version 3 for older direct clients and explicit
output-region capture.

All capture sources support `wl_shm` and XRGB8888 DMA-BUFs. Output requests
complete on a real presentation edge of the selected output, so continuous
output capture follows that output's refresh cadence instead of spinning the
Wayland event loop. A foreign-toplevel request is rendered into an isolated
target from that toplevel's surface tree, so its pixels do not depend on
occlusion or its position within the composed desktop. Buffer constraints are
republished when the toplevel size or effective output scale changes, and an
unmapped toplevel closes its foreign handle and stops its capture sessions.

Denial reconstructs the capture atlas in logical desktop orientation. Native
scanout buffers are sampled with their `wl_output.transform` exactly once.
`ext-image-copy-capture-v1` buffers advertise normal orientation, while legacy
`zwlr-screencopy-unstable-v1` buffers retain the output's native pixel axes as
required by clients that combine the frame with `wl_output.transform`. The
built-in region selector and direct capture clients therefore both produce
upright results for normal, rotated, and reflected outputs.

## The cursor

Every capture of an output, Denial's own screenshots and Wayland clients
alike, says whether it wants the cursor, and every output frame records where
it shows the cursor: not at all, drawn into the image, on the cursor plane, or
held back. A capture takes the frame on screen only when that record fits:

- With the cursor plane, the image never holds the cursor, so a capture
  without cursor takes the frame at once.
- Without a plane (HDR output, fingerprint screen, a plane the display
  refused), the scene holds the cursor back for the frames a capture without
  cursor waits for, and draws it again once the capture has its frame.
- A capture that wants the cursor (`grim -c`) gets it drawn into the image.

A capture without cursor that follows another on the same output within
250 ms, or that continues an image-copy session or damage stream, belongs to a
stream and takes frames as they come: holding the cursor back for every frame
would hide it from the screen. The built-in screenshot waits for frames
without cursor on every output that is on, for at most one second.

## The preview card

After every built-in screenshot, the whole screen and a region alike, the
shell shows a card with the capture's thumbnail and the rows Edit, Share
and Delete.

- On the phone it sits bottom-left, 16 lp from the edge and 16 lp above
  the gesture area. On a desk it takes the corner of the notification
  column (`overlays.notifications`: anchor and margin), on the output a
  region came from, and banners stack above it. A region under the card
  sends it to the other bottom corner.
- It leaves after 5 s. A finger or the pointer on it holds the time; let
  go, it has at least 2 s left. A swipe toward its side or down takes it
  away and keeps the file. A new screenshot replaces it. It never takes
  keyboard focus.
- The thumbnail and Edit open the file in `denial-markup`; Share opens it
  at the editor's Share sheet. Without the editor, the card has Delete
  alone.
- Delete deletes the file at once and its item in the clipboard history.
  "Screenshot deleted" offers Undo for 4 s, which writes the file back;
  the clipboard item stays gone.

### What deniald tells the shell

- `ScreenshotPending` (with a request id) before a screenshot without
  selection, and `ScreenshotRegion` before a region selection freezes the
  screen. The shell takes the card off screen, waits two frames and
  answers with the `ScreenshotPrepared` system command. The screenshot
  waits for that answer, 250 ms at most, then for frames without cursor
  as above. A shell that never answers costs each screenshot 250 ms.
- `ScreenshotSaved` once the writer has saved the PNG and put it on the
  clipboard: the path, what it shows (the rectangle in scene logical
  pixels, the scale, the pixel size), the clipboard history item and,
  for a region, the output. `ScreenshotCaptured` still marks the moment
  the pixels are copied, for the phone's flash.

### The editor

The shell runs, through deniald's application launcher,

```sh
denial-markup [--share] [--fresh] [--scale S] [--from X,Y,W,H] PATH
```

found on `PATH`, else at `/usr/lib/denial-apps/denial-markup`. `--fresh`
marks a capture the card was made for, which the editor may overwrite;
`--scale` is the capture's image pixels per logical pixel; `--from` is the
thumbnail's rectangle on its output, in the shell's logical pixels, where
the editor's image grows from. The card stays in place until a new
window appears, 1.5 s at most.

The editor's window opens over the app in front, as that app's dialog
would: on the phone the app is not minimized behind it, and it is in
front again when the editor closes, unless another window came to front
meanwhile.

On Done with a saved result the editor prints `saved <absolute path>`,
then optionally `redacted`, and exits 0; closing without saving prints
nothing. The launcher reports neither the exit nor the output, so the
shell starts the editor inside a `/bin/sh` wrapper that writes both to
`$XDG_RUNTIME_DIR/denial/markup-<pid>-<n>.result`. When the result is a
save, the card comes back with the edit for 5 s; `redacted` also removes
the unedited capture from the clipboard history.

## Direct capture

Tools such as `grim` and `wf-recorder` can connect directly to the Denial
Wayland display. Full-output and explicit-coordinate `grim` captures work.

Denial advertises `zwlr_layer_shell_v1`, which interactive `slurp` region
selection uses.

## Desktop portals

Sandboxed applications, browsers, and OBS use PipeWire through a desktop
portal. The session requires PipeWire, `xdg-desktop-portal`,
`xdg-desktop-portal-gtk`, and
[`xdg-desktop-portal-wlr`](https://github.com/emersion/xdg-desktop-portal-wlr).

For a development session, install or refresh the portal routing with:

```sh
tools/denial-pc install-session
```

The first-party packages install the equivalent configuration. It routes the
Screenshot portal interface to the `wlr` backend and ScreenCast to
`denial-portal`, which asks what an app may record and has the `wlr` backend
make the streams, while leaving general desktop portals with GTK. Current
`xdg-desktop-portal-wlr` versions prefer Denial's `ext-image-copy-capture-v1`
path and retain the legacy protocol as a compatibility fallback. The backend
turns captured frames into PipeWire streams; PipeWire is intentionally not
linked into the compositor process itself.

At its first ready frame, Denial activates the packaged
`denial-session.target`, which binds the standard systemd
`graphical-session.target`. Portal activation is deliberately gated on that
ready point so a backend never inherits an unset or stale Wayland socket.

The `wlr` backend makes one stream per session and has a program choose its
source. Denial configures `denial-portal --choose-source` in place of the
default `slurp` chooser: it passes the list to the running `denial-portal`,
which shows Denial's own picker, `/usr/lib/denial-apps/polkit --screen-share`,
the program that draws Denial's other dialogs (`apps/polkit` in denial-apps).
When an app may record several sources and the user picks several,
`denial-portal` opens one `wlr` session for each. The `wlr` backend waits
synchronously for the choice, so neither the picker nor `denial-portal` may
call back into it before they answer.

An app can ask to record the same again without a question (`persist_mode`).
The picker offers that to the user, and only when they turn it on does Start
return `restore_data`, which the portal frontend keeps and gives the app a
token for. The data names what was shared:

- a screen by its EDID maker, model and serial number, the identity ICC
  profiles are kept by, wherever it is connected. One without a serial number
  must be on the same connector, and one without an EDID must be a built-in
  panel. Two connected displays with the same identity are not told apart;
- a window by the compositor's identifier for it, so until it closes.

When the app comes back with its token, the same sources are shared without the
picker only if every one of them is found. Otherwise the user is asked, as
when the app was never let back in. Settings > Permissions lists the apps that
come back this way and makes them ask again. The picker's options are described
in `compositor/denial-portal/src/screen_cast.rs`.

## Current limitations

- Foreign-toplevel capture contains the client-owned toplevel surface tree,
  without Flutter-owned server decorations or the shell cursor.
