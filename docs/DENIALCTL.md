# denialctl

`denialctl` is Denial's native command-line client. It talks directly to the
compositor's per-user control socket and never depends on the Flutter shell
being able to render, process input, or receive a platform message.

That makes it both an inspection tool and the recovery path for live UI
development.

## Discovery and security

The client resolves the socket in this order:

1. `--socket PATH`;
2. `DENIAL_SOCKET`; then
3. `$XDG_RUNTIME_DIR/denial/control.sock`.

The path must be absolute, refer directly to a Unix socket, and have no
group/other permission bits. A normal Denial session creates its directory as
`0700`, its socket as `0600`, and exports `DENIAL_SOCKET` to launched
applications and the systemd/D-Bus activation environments.

## Runtime and recovery

Inspect the complete UI-development state:

```sh
denialctl ui status
```

Install the optional development package, then create, prepare, select, and
start a version-matched editable UI:

```sh
sudo pacman -S denial-ui-development
denialctl ui setup
```

Installations whose executables are outside `/usr/bin` can set
`DENIAL_CONTROL_TOOL` to the `denialctl` path and
`DENIAL_DEVELOPMENT_TOOL` to the `denial-ui` path. The shell uses both
overrides for its setup action, and `denialctl` uses the development-tool
override when it prepares the workspace.

The default source root is `~/DenialUI`; pass an explicit destination to
`ui setup` when preferred. Initial setup clones the branch or release recorded
by the package from GitHub and rejects it unless its commit matches the
installed source metadata. Compilation then uses the packaged source overlay
and locked dependencies offline. The resulting checkout starts on `main` with
the official Denial repository as `origin`. Existing checkouts are reused only
when they contain a valid Flutter workspace, and are never overwritten.

Advanced users can still select and start a manually managed source tree:

```sh
denial-ui prepare /absolute/path/to/denial/dart_shell
denialctl ui workspace /absolute/path/to/denial/dart_shell
denialctl ui live on
```

Return to the packaged optimized UI:

```sh
denialctl ui restore
```

`ui restore` does not ask the running Flutter code to cooperate. The native
controller accepts the command and replaces the Flutter runtime while
Wayland clients, KMS ownership, and the compositor session remain alive.

Runtime-mode commands wait for the requested mode by default. Use
`--no-wait` when a script only needs confirmation that the transition was
accepted.

The complete UI command set is:

```text
denialctl ui status
denialctl ui setup [PATH]
denialctl ui workspace PATH
denialctl ui live on|off
denialctl ui reload
denialctl ui restart
denialctl ui build
denialctl ui restore
denialctl ui revert
denialctl ui auto-reload on|off
denialctl ui vm-service
```

Commands whose backing capability is not implemented return an explicit
`rejected` error. Their names are already reserved so the CLI does not need a
second incompatible design when native file watching, VM-service control,
optimized builds, and rollback are completed.

## General status and outputs

Show a concise compositor summary:

```sh
denialctl status
```

List connected outputs, their active modes, positions, scales, power state,
and the current output-configuration serial:

```sh
denialctl outputs
```

Display changes continue to use the complete transactional output API. The
first `denialctl` version intentionally inspects that state but does not
provide a partial per-field mutation syntax which could bypass the existing
all-output validation and rollback model.

## Windows, idle inhibitors and the current game

```sh
denialctl windows
denialctl windows --json
```

`--json` before the command also works. It prints just `result` from the
following [v1](protocol/control-v1.md) exchange. Send one UTF-8 JSON line to
`DENIAL_SOCKET` and read one JSON line back (wrapped here for clarity).
Omit `params` or use `null` or `{}`. Older compositors return `unknown_method`.

```json
{"version":1,"id":7,"method":"windows.get"}
```

```json
{
  "version":1,"id":7,"ok":true,
  "result":{
    "windows":[{"id":"17","pid":42,"app_id":"org.game","title":"Game",
                "output":"DSI-1","focused":true,"fullscreen":true,
                "minimized":false,"paused":false}],
    "idle_inhibitors":[{"pid":42,"window":"17","why":"wayland"}],
    "game":{"window":"17","pid":42,"floors":[{"tid":55,"util_min":512}]}
  }
}
```

- `windows` lists mapped toplevels, including minimized windows. Treat `id`
  as an opaque string stable for the surface lifetime. `output` is the
  connector or null. `pid` comes from Wayland client credentials or the X11
  window's reported PID (not verified); it is null if unknown. Do not use
  this information to authorize actions. `paused` means Denial withholds
  frame callbacks for a minimized phone window, not that the process stopped.
- `idle_inhibitors` lists active holds. `wayland` names the visible owning
  window. `portal` covers ScreenSaver and XDG portal requests, which name
  no Denial window. The owner PID can be null. With an older or unavailable
  portal, one anonymous record represents the aggregate idle hold. `caffeine`
  means automatic screen power-off is disabled in Denial's idle policy;
  it has no PID or window. Media players appear under the mechanism they
  use: playback alone does not inhibit idle. Suspend-only requests do not
  keep the display on.
- `game` is null unless Denial tracks a focused fullscreen game. Denial sets
  per-thread Linux utilization floors (`util_min`, 0–1024), not frequencies
  per CPU. `floors` lists positive targets; it is empty if none are set or
  the scheduling worker is unavailable. Remote game thread IDs can belong
  to another process. The snapshot does not consume pending client updates.

This method is read-only. It does not add a close command: all applications
with access to the session socket can inspect windows, and inspection does
not need to let them dismiss another application's windows.

## Color correction

Show whether displays get their gamut correction, or switch it off and on to
compare. Screenshots never include it:

```sh
denialctl color correction
denialctl color correction off
denialctl color correction on
```

Give a display its ICC profile, as made by DisplayCAL or a colorimeter's own
software. Its matrix replaces the EDID's primaries in the gamut correction, and
its calibration curves and tone curves go into the display's gamma LUT. The
profile follows the monitor to any connector; screenshots never include it:

```sh
denialctl color icc
denialctl color icc DP-1 load ~/.local/share/icc/display.icc
denialctl color icc DP-1 clear
```

Grade the whole desktop with a `.cube` 3D LUT, as exported by Resolve and most
grading tools. Like the correction, it never reaches screenshots:

```sh
denialctl color lut load ~/luts/warm.cube
denialctl color lut clear
denialctl color
```

Grade one app instead, by its app ID. Unlike the desktop LUT this is part of the
picture, so screenshots and recordings include it:

```sh
denialctl color app org.mozilla.firefox lut load ~/luts/warm.cube
denialctl color apps
denialctl color app org.mozilla.firefox lut clear
```

Show HDR on a display whose EDID offers PQ, with SDR content at a chosen white
in cd/m² (203 by default). `srgb` is for displays that show a PQ signal stated
as BT.2020 with sRGB primaries:

```sh
denialctl color hdr
denialctl color hdr DP-4 on 150 srgb
denialctl color hdr DP-4 off
```

Open the color tuning editor, a shell panel that grades the desktop or a
picked app live:

```sh
denialctl color tune
```

Super+Alt+P opens and closes it too.

Every color change is saved in the `color` section of the settings document
and applies again at the next start. A LUT or profile is saved by the absolute
path it was read from; one that no longer reads is skipped and stays saved.

## Machine-readable output

Every read and action command supports `--json`:

```sh
denialctl --json status
denialctl --json ui status
denialctl --json outputs
```

Standard output then contains only formatted JSON. Diagnostics and transport
errors go to standard error, and rejected or failed commands return a nonzero
exit status.

The underlying versioned protocol is documented in
[Control protocol v1](protocol/control-v1.md).
