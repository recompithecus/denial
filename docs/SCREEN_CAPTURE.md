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

### Private details

When Settings › Privacy › "Private details in images" › After a
screenshot is on (`privacy.details.screenshot` in
`$XDG_CONFIG_HOME/denial/settings.json`, on by default), the shell runs

```sh
denial-redact check PATH --json --context screenshot --preview OUT --scale S
```

through deniald's launcher once the capture is saved (nutus
`apps/redact`; found on `PATH`, else at
`/usr/lib/denial-apps/denial-redact`). Only `status: "found"` changes the
card; nothing found, a skip, the switch off, a failure or a missing tool
leave today's card as it is.

- With finds the card grows in place (460 lp wide, 560 from a 760-lp
  screen; the thumbnail up to 260 lp tall, at most 22 % of the screen's
  height) and stays 8 s. The thumbnail shows each find as the pixelation
  Hide writes (the tool's preview), outlined in white. Beside it: a shield
  and the tool's title in the caution tone (`performanceWarning`), the
  kinds ("3 private details", "Email, phone number and card number") with
  Not now, then Review, Share and Delete. Under all of it, 12 lp apart, a
  full-width 56-lp button "Hide 3 details" filled with the caution tone.
  Under 380 lp of card the words go across the top; when the stack does
  not fit in 42 % of the height the three rows go side by side.
- Hide runs `denial-redact hide PATH --json --keep-original --scale S
  --boxes -` with the check's object on stdin, which replaces the file in
  place and keeps the original for 24 h. The clipboard item is then
  replaced with the hidden file and the old one dropped (clipboard command
  8, `docs/protocol/CHANNEL_INVENTORY.md`); if the clipboard refuses, the
  old item is deleted. The tone and the button go: the card reads "3
  details hidden · In the saved file and the clipboard" in neutral ink
  with Undo, then Edit, Share and Delete, for another 8 s.
- Undo runs `denial-redact restore PATH --json` and puts the original on
  the clipboard the same way; the card shows the finds again.
- Review opens the editor, whose Redact tool finds the same details.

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

## Screen recording

The shell records the screen with the optional `screen-record` program
(Phonewave's `services/screen/screen-record`) and `ffmpeg`. Without
`screen-record` on `PATH` there is nothing to record with: the shade has no
tile, the notification centre no button, and the chord does nothing.

- **Start and stop.** The shade's Record screen tile, the notification
  centre's button on a desk, and in the mobile shell Power plus Volume Up,
  the sibling of the screenshot's Power plus Volume Down: the keys join in
  either order, and Volume Up waits 150 ms for Power before it changes the
  volume. deniald sends the shell `ScreenRecordingToggle`; the shell owns
  the recording. There is no countdown. The same three, and a tap on the
  pill, stop it.
- **The pill.** While the screen is recorded, the phone's status strip
  shows a red pill in the clock's place: a stop square and the elapsed
  time, 28 lp high in a 48 lp target. Nothing else marks a recording. Over
  a full-screen app the strip, and so the pill, is out of sight; the chord
  still stops. A desk's bar has no pill yet; the notification centre's
  button shows that a recording runs.
- **The file.** `$XDG_VIDEOS_DIR/Screen recordings/`, else
  `~/Videos/Screen recordings/`, named `Recording-YYYYMMDD-HHMMSS.mp4`:
  H.264 at the output's own pixel size and 60 frames a second, with the
  system's sound as AAC. The sound is the monitor of the default sink
  (PulseAudio's `@DEFAULT_MONITOR@`, which pipewire-pulse answers), never
  the microphone; without a PulseAudio socket the recording has no sound.
- **The card.** When a recording ends, the preview card slides in with
  the recording's first frame and its length, and Edit, Share and Delete
  as after a screenshot. Edit and Share open `denial-clip`; Delete sets
  the file aside under a hidden name and deletes it when Undo's four
  seconds are over. A recording that did not start, or left no video,
  says "Could not record the screen" in the card's place.

### The recorder

The shell runs, through deniald's application launcher,

```sh
screen-record capture --size SHORTER_SIDE --fps 60 -- \
  [-f pulse -i @DEFAULT_MONITOR@] -map 0:v [-map 1:a -c:a aac -b:a 160k \
  -shortest -shortest_buf_duration 0.5] -c:v libx264 -preset ultrafast \
  -crf 20 -g 60 -pix_fmt yuv420p -threads 2 \
  -movflags +hybrid_fragmented -n PATH
```

`screen-record` takes the first output's frames through
`ext-image-copy-capture-v1` in DMA-BUFs and pipes them to ffmpeg at a
constant rate; `--size` is the output's shorter side in pixels, so nothing
is scaled. It needs a render node at `/dev/dri/renderD128`, and an ffmpeg
with libx264, AAC and the `pulse` input.

- The encoder is x264 in software, because a hardware encoder is not there
  on every device and `screen-record capture` uses none. On a Ryzen 5 7600X
  a 1216x2688 recording at 60 frames a second takes about 1.2 cores and
  writes about 24 Mbit/s (180 MB a minute) of a scrolling terminal;
  `superfast` would take about 1.7 cores and write a third of that. The
  phone's cost is not measured.
- `hybrid_fragmented` writes the file in fragments and makes it an
  ordinary MP4 when the recording ends properly. If the recorder or the
  session is killed, the file stays fragmented and plays up to its last
  whole second.
- The launcher reports neither the process nor its exit, so a `/bin/sh`
  wrapper keeps `screen-record`'s own state file,
  `$XDG_RUNTIME_DIR/screen-record` (the recorder's process ID and the
  file, on two lines, while it records), and writes the exit status to
  `$XDG_RUNTIME_DIR/screen-record.exit` when it has ended. The shell stops
  the recorder with SIGINT, as `screen-record stop` does.
- The shell follows the state file, not its own child: a recording goes on
  through a shell reload and keeps its time, and a recording the plain
  `screen-record` started (1080 pixels, no sound, `Screen recording
  DATE.mp4` in the same folder) shows the pill, stops and gets its card the
  same way.
- When any recording ends, the shell asks ffmpeg for the file's first
  frame, length and size (`ffmpeg -i PATH -frames:v 1 …`, about 0.1 s).
  Without ffmpeg the card shows a camera and no length.

### The editor

```sh
denial-clip --fresh --from X,Y,W,H PATH    # Edit, and a tap on the thumbnail
denial-clip --fresh --share PATH           # Share
```

found and run as `denial-markup` is, with result files named
`clip-<pid>-<n>.result`. On `saved <absolute path>` the card comes back
with the edit's first frame and length. Without `denial-clip` the card has
Delete alone; an editor that does not start, or ends with an error, says
"Could not open the editor" in the card's place, for `denial-markup` too.

### What is in a recording

The card is never in a recording: when one starts, the card leaves the
screen and the recorder is started two frames later, and the next card
shows only after the recorder has ended.

The pill is in the recording. Flutter draws the whole shell into each
output's buffer and a capture copies that finished buffer, so deniald
cannot leave one shell element out; a screenshot is free of its card only
because the shell hides the card first. `RecordingPillMetrics.shownWhileRecording`
is the switch for a strip without the pill.

Leaving the pill out for real would mean composing in two steps: the
engine marks the pill's slice (a cut in `flow/embedded_views.h` and
`embedder_external_view_embedder.cc` of the Flutter fork, with a Dart
widget that asks for it), Stagecraft draws marked slices after everything
else (`compositor/stagecraft/src/device.rs`, `record.rs`, and the GLES
composition in the engine), and output capture copies the buffer between
the two steps instead of the presented one
(`wayland_frontend/screencopy.rs`, `submit_screencopy`). That costs one
more copy of the output per captured frame.

## Direct capture

Tools such as `grim` and `wf-recorder` can connect directly to the Denial
Wayland display. Full-output and explicit-coordinate `grim` captures work.

Denial advertises `zwlr_layer_shell_v1`, which interactive `slurp` region
selection uses.

## Desktop portals

Sandboxed applications, browsers, and OBS use PipeWire through a desktop
portal. The session requires PipeWire, `xdg-desktop-portal`,
`xdg-desktop-portal-gtk`, and
[`xdg-desktop-portal-wlr`](https://github.com/emersion/xdg-desktop-portal-wlr)
0.9.0 or newer. Older versions share too, but can end every running share with
a protocol error ("create_frame sent before the previous frame was
destroyed"), as happened with an app that recorded two screens, and can leave
a still screen without a first picture.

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
come back this way and makes them ask again, which also ends what they share
because of it. The picker's options are described in
`compositor/denial-portal/src/screen_cast.rs`.

## Current limitations

- A client that draws apps larger (`apps.scale` above 1) sees the output
  that many times smaller, and `zwlr-screencopy-unstable-v1` reads the
  region of `capture_output_region` in the compositor's logical pixels, not
  the client's. `wf-recorder -o OUTPUT` asks for the region xdg-output
  gave it, so at `apps.scale` 1.25 it records the top-left 80 % of the
  output (972x2150 of 1216x2688). `capture_output` and the ext output
  source, which `screen-record` uses, take the whole output.
- `screen-record` records the first output only, and opens
  `/dev/dri/renderD128`.
- Foreign-toplevel capture contains the client-owned toplevel surface tree,
  without Flutter-owned server decorations or the shell cursor.
