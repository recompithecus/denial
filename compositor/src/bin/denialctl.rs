#![forbid(unsafe_code)]

use std::env;
use std::error::Error;
use std::ffi::{OsStr, OsString};
use std::fmt;
use std::fs;
use std::io::{BufReader, Read, Write};
use std::os::unix::fs::{FileTypeExt, PermissionsExt};
use std::os::unix::net::UnixStream;
use std::path::{Component, Path, PathBuf};
use std::process::{Command as ProcessCommand, ExitCode};
use std::sync::atomic::{AtomicU64, Ordering};
use std::thread;
use std::time::{Duration, Instant};

use serde::Deserialize;
use serde_json::{Value, json};

const PROTOCOL_VERSION: u32 = 1;
const MAX_RESPONSE_BYTES: usize = 4 * 1024 * 1024;
const IO_TIMEOUT: Duration = Duration::from_secs(25);
const MODE_SWITCH_TIMEOUT: Duration = Duration::from_secs(30);
const POLL_INTERVAL: Duration = Duration::from_millis(75);
const SCREEN_POLL_INTERVAL: Duration = Duration::from_secs(1);
const DENIAL_GIT_REMOTE: &str = "https://github.com/denialwm/denial.git";
const UI_SOURCE_MARKER: &str = ".denial-ui-source.json";
const MAX_SOURCE_MARKER_BYTES: usize = 64 * 1024;
const MAX_TOOL_OUTPUT_BYTES: usize = 64 * 1024;
static TEMPORARY_SEQUENCE: AtomicU64 = AtomicU64::new(0);

fn main() -> ExitCode {
    if let Err(error) = denial_core::cpu_affinity::restore_tool_affinity() {
        eprintln!("denialctl: could not restore application CPU affinity: {error}");
        return ExitCode::FAILURE;
    }
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("denialctl: {error}");
            ExitCode::FAILURE
        }
    }
}

fn installed_path(relative: &str) -> PathBuf {
    env::current_exe()
        .ok()
        .as_deref()
        .and_then(|executable| installed_path_from(executable, relative))
        .unwrap_or_else(|| PathBuf::from(relative))
}

fn installed_sibling(name: &str) -> PathBuf {
    env::current_exe()
        .ok()
        .and_then(|executable| executable.parent().map(|bin| bin.join(name)))
        .unwrap_or_else(|| PathBuf::from(name))
}

fn installed_path_from(executable: &Path, relative: &str) -> Option<PathBuf> {
    let bin = executable.parent()?;
    let prefix = bin.parent()?;
    Some(prefix.join(relative))
}

fn executable_on_path(name: &str) -> Option<PathBuf> {
    env::var_os("PATH")
        .into_iter()
        .flat_map(|path| env::split_paths(&path).collect::<Vec<_>>())
        .map(|directory| directory.join(name))
        .find_map(|candidate| {
            let metadata = fs::metadata(&candidate).ok()?;
            if metadata.is_file() && metadata.permissions().mode() & 0o111 != 0 {
                fs::canonicalize(candidate).ok()
            } else {
                None
            }
        })
}

#[cfg(test)]
mod installed_path_tests {
    use super::*;

    #[test]
    fn derives_resources_from_the_executable_prefix() {
        let executable = Path::new("/nix/store/denial/bin/denialctl");
        assert_eq!(
            installed_path_from(executable, "share/denial/ui-development/workspace"),
            Some(PathBuf::from(
                "/nix/store/denial/share/denial/ui-development/workspace"
            ))
        );
    }

    #[test]
    fn rejects_an_executable_without_an_install_prefix() {
        assert_eq!(
            installed_path_from(Path::new("denialctl"), "share/denial"),
            None
        );
    }
}

fn run() -> Result<(), CliError> {
    let options = Options::parse(env::args_os().skip(1))?;
    if matches!(options.command, Command::Help) {
        print_help();
        return Ok(());
    }
    if matches!(options.command, Command::Version) {
        println!("denialctl {}", denial_core::version());
        return Ok(());
    }

    let socket = resolve_socket_path(options.socket.as_deref())?;
    let mut client = ControlClient::new(socket);
    execute(&mut client, &options)
}

#[derive(Debug)]
struct Options {
    json: bool,
    wait: bool,
    socket: Option<PathBuf>,
    command: Command,
}

#[derive(Debug, PartialEq)]
enum HdrSwitch {
    Off,
    /// With an SDR white in cd/m² and signal primaries, or the compositor's
    /// defaults.
    On {
        white: Option<f64>,
        primaries: Option<&'static str>,
    },
}

#[derive(Debug)]
enum Command {
    Help,
    Version,
    Status,
    Outputs,
    Windows,
    Color,
    ColorCorrection(Option<bool>),
    /// Switch an output, or `None` for the state.
    Hdr(Option<(String, HdrSwitch)>),
    /// Load (`Some(path)`) or clear (`None`) an output's ICC profile, or
    /// `None` for the state.
    Icc(Option<(String, Option<PathBuf>)>),
    ColorLut(Option<Option<PathBuf>>),
    AppLuts,
    ColorTune,
    AppLut {
        app_id: String,
        path: Option<PathBuf>,
    },
    UiStatus,
    UiSetup(Option<PathBuf>),
    UiWorkspace(PathBuf),
    UiActivate(PathBuf),
    UiLive(bool),
    UiAction {
        method: &'static str,
        expected_mode: Option<&'static str>,
    },
    UiAutoReload(bool),
    UiVmService,
}

impl Options {
    fn parse(arguments: impl IntoIterator<Item = OsString>) -> Result<Self, CliError> {
        let mut arguments = arguments.into_iter().peekable();
        let mut json = false;
        let mut wait = true;
        let mut socket = None;

        while let Some(argument) = arguments.peek() {
            if argument.as_os_str() == OsStr::new("--json") {
                json = true;
                arguments.next();
            } else if argument.as_os_str() == OsStr::new("--no-wait") {
                wait = false;
                arguments.next();
            } else if argument.as_os_str() == OsStr::new("--socket") {
                arguments.next();
                socket =
                    Some(PathBuf::from(arguments.next().ok_or_else(|| {
                        CliError::usage("--socket requires a path")
                    })?));
            } else if argument.as_os_str() == OsStr::new("--help")
                || argument.as_os_str() == OsStr::new("-h")
            {
                return Ok(Self {
                    json,
                    wait,
                    socket,
                    command: Command::Help,
                });
            } else if argument.as_os_str() == OsStr::new("--version")
                || argument.as_os_str() == OsStr::new("-V")
            {
                return Ok(Self {
                    json,
                    wait,
                    socket,
                    command: Command::Version,
                });
            } else if argument.to_string_lossy().starts_with('-') {
                return Err(CliError::usage(format!(
                    "unknown option {}",
                    argument.to_string_lossy()
                )));
            } else {
                break;
            }
        }

        let mut arguments: Vec<_> = arguments.collect();
        if arguments == ["windows", "--json"] {
            arguments.pop();
            json = true;
        }
        let command = parse_command(arguments)?;
        Ok(Self {
            json,
            wait,
            socket,
            command,
        })
    }
}

fn parse_command(arguments: Vec<OsString>) -> Result<Command, CliError> {
    let words = arguments
        .iter()
        .map(|argument| argument.to_str())
        .collect::<Option<Vec<_>>>()
        .ok_or_else(|| CliError::usage("command arguments must be valid UTF-8"))?;
    match words.as_slice() {
        [] => Err(CliError::usage("a command is required")),
        ["help"] => Ok(Command::Help),
        ["version"] => Ok(Command::Version),
        ["windows"] => Ok(Command::Windows),
        ["status"] => Ok(Command::Status),
        ["outputs"] | ["output", "status"] => Ok(Command::Outputs),
        ["color"] | ["color", "status"] => Ok(Command::Color),
        ["color", "lut"] | ["color", "lut", "status"] => Ok(Command::ColorLut(None)),
        ["color", "lut", "load", _] => Ok(Command::ColorLut(Some(Some(lut_path(&arguments[3])?)))),
        ["color", "lut", "clear"] => Ok(Command::ColorLut(Some(None))),
        ["color", "apps"] => Ok(Command::AppLuts),
        ["color", "tune"] => Ok(Command::ColorTune),
        ["color", "app", app_id, "lut", "load", _] => Ok(Command::AppLut {
            app_id: (*app_id).to_owned(),
            path: Some(lut_path(&arguments[5])?),
        }),
        ["color", "app", app_id, "lut", "clear"] => Ok(Command::AppLut {
            app_id: (*app_id).to_owned(),
            path: None,
        }),
        ["color", "correction"] | ["color", "correction", "status"] => {
            Ok(Command::ColorCorrection(None))
        }
        ["color", "correction", value] => Ok(Command::ColorCorrection(Some(parse_switch(value)?))),
        ["color", "hdr"] | ["color", "hdr", "status"] => Ok(Command::Hdr(None)),
        ["color", "icc"] | ["color", "icc", "status"] => Ok(Command::Icc(None)),
        ["color", "icc", output, "load", _] => Ok(Command::Icc(Some((
            (*output).to_owned(),
            Some(lut_path(&arguments[4])?),
        )))),
        ["color", "icc", output, "clear"] => Ok(Command::Icc(Some(((*output).to_owned(), None)))),
        ["color", "hdr", output, "off"] => {
            Ok(Command::Hdr(Some(((*output).to_owned(), HdrSwitch::Off))))
        }
        ["color", "hdr", output, "on", options @ ..] if options.len() <= 2 => {
            let (mut white, mut primaries) = (None, None);
            for option in options {
                match *option {
                    "bt2020" if primaries.is_none() => primaries = Some("bt2020"),
                    "srgb" if primaries.is_none() => primaries = Some("srgb"),
                    value if white.is_none() => {
                        white = Some(
                            value
                                .parse::<f64>()
                                .ok()
                                .filter(|white| white.is_finite())
                                .ok_or_else(|| {
                                    CliError::usage(format!(
                                        "expected SDR white in cd/m², bt2020 or srgb, got {value:?}"
                                    ))
                                })?,
                        );
                    }
                    value => {
                        return Err(CliError::usage(format!("unexpected {value:?}")));
                    }
                }
            }
            Ok(Command::Hdr(Some((
                (*output).to_owned(),
                HdrSwitch::On { white, primaries },
            ))))
        }
        ["ui"] | ["ui", "status"] => Ok(Command::UiStatus),
        ["ui", "setup"] => Ok(Command::UiSetup(None)),
        ["ui", "setup", _] => Ok(Command::UiSetup(Some(PathBuf::from(&arguments[2])))),
        ["ui", "activate", _] => Ok(Command::UiActivate(PathBuf::from(&arguments[2]))),
        ["ui", "workspace", _] => Ok(Command::UiWorkspace(PathBuf::from(&arguments[2]))),
        ["ui", "live", value] | ["ui", "dev", value] => Ok(Command::UiLive(parse_switch(value)?)),
        ["ui", "auto-reload", value] => Ok(Command::UiAutoReload(parse_switch(value)?)),
        ["ui", "reload"] => Ok(Command::UiAction {
            method: "ui.reload",
            expected_mode: None,
        }),
        ["ui", "restart"] => Ok(Command::UiAction {
            method: "ui.restart",
            expected_mode: None,
        }),
        ["ui", "build"] | ["ui", "profile"] => Ok(Command::UiAction {
            method: "ui.build",
            expected_mode: Some("custom_optimized"),
        }),
        ["ui", "restore"] | ["ui", "official"] => Ok(Command::UiAction {
            method: "ui.restore",
            expected_mode: Some("official_optimized"),
        }),
        ["ui", "revert"] => Ok(Command::UiAction {
            method: "ui.revert",
            expected_mode: Some("custom_optimized"),
        }),
        ["ui", "vm-service"] | ["ui", "uri"] => Ok(Command::UiVmService),
        _ => Err(CliError::usage(format!(
            "unknown command {}",
            words.join(" ")
        ))),
    }
}

fn parse_switch(value: &str) -> Result<bool, CliError> {
    match value {
        "on" | "enable" | "enabled" | "true" | "1" => Ok(true),
        "off" | "disable" | "disabled" | "false" | "0" => Ok(false),
        _ => Err(CliError::usage(format!(
            "expected on or off, got {value:?}"
        ))),
    }
}

fn execute(client: &mut ControlClient, options: &Options) -> Result<(), CliError> {
    match &options.command {
        Command::Help | Command::Version => unreachable!("handled before socket discovery"),
        Command::Status => {
            let ui = client.request("ui.get", Value::Null)?;
            let outputs = client.request("outputs.get", Value::Null)?;
            if options.json {
                print_json(&json!({
                    "ui": ui.result,
                    "outputs": outputs.result,
                }))?;
            } else {
                let ui_state = decode_ui_state(&ui.result)?;
                let output_state = decode_output_state(&outputs.result)?;
                print_status(&ui_state, &output_state);
            }
        }
        Command::Windows => {
            let response = client.request("windows.get", Value::Null)?;
            if options.json {
                print_json(&response.result)?;
            } else {
                print_windows(&response.result);
            }
        }
        Command::Outputs => {
            let response = client.request("outputs.get", Value::Null)?;
            if options.json {
                print_json(&response.result)?;
            } else {
                print_outputs(&decode_output_state(&response.result)?);
            }
        }
        Command::UiStatus => {
            let response = client.request("ui.get", Value::Null)?;
            emit_ui_result(&response.result, options.json, false)?;
        }
        Command::UiSetup(destination) => {
            setup_ui_workspace(client, options, destination.as_deref())?;
        }
        Command::UiActivate(path) => {
            let bundle = fs::canonicalize(path).map_err(CliError::io)?;
            let response = client.request("ui.activate", json!({"path": bundle}))?;
            let result = finish_ui_action(
                client,
                response,
                options.wait.then_some("custom_optimized"),
                options.json,
            )?;
            emit_ui_result(&result, options.json, true)?;
        }
        Command::UiWorkspace(path) => {
            let workspace = validate_workspace(path)?;
            let response = client.request(
                "ui.workspace.set",
                json!({"path": workspace.to_string_lossy()}),
            )?;
            let result = finish_ui_action(client, response, None, options.json)?;
            emit_ui_result(&result, options.json, true)?;
        }
        Command::UiLive(enabled) => {
            let method = if *enabled {
                "ui.live.enable"
            } else {
                "ui.live.disable"
            };
            let expected = if *enabled {
                "live_development"
            } else {
                "official_optimized"
            };
            let response = client.request(method, Value::Null)?;
            let result = finish_ui_action(
                client,
                response,
                options.wait.then_some(expected),
                options.json,
            )?;
            emit_ui_result(&result, options.json, true)?;
        }
        Command::UiAction {
            method,
            expected_mode,
        } => {
            let response = client.request(method, Value::Null)?;
            let result = finish_ui_action(
                client,
                response,
                options.wait.then_some(*expected_mode).flatten(),
                options.json,
            )?;
            emit_ui_result(&result, options.json, true)?;
        }
        Command::UiAutoReload(enabled) => {
            let response = client.request("ui.auto_reload.set", json!({"enabled": enabled}))?;
            let result = finish_ui_action(client, response, None, options.json)?;
            emit_ui_result(&result, options.json, true)?;
        }
        Command::UiVmService => {
            let response = client.request("ui.get", Value::Null)?;
            let state = decode_ui_state(&response.result)?;
            if state.vm_service_uri.is_empty() {
                return Err(CliError::new(
                    "the live Flutter runtime is not exposing a VM service",
                ));
            }
            if options.json {
                print_json(&json!({"vm_service_uri": state.vm_service_uri}))?;
            } else {
                println!("{}", state.vm_service_uri);
            }
        }
        _ => return execute_color(client, options),
    }
    Ok(())
}

fn execute_color(client: &mut ControlClient, options: &Options) -> Result<(), CliError> {
    match &options.command {
        Command::Color => {
            let correction = client.request("color.correction.get", Value::Null)?;
            let lut = client.request("color.lut.get", Value::Null)?;
            let apps = client.request("color.app.lut.get", Value::Null)?;
            let hdr = client.request("color.hdr.get", Value::Null)?;
            let icc = client.request("color.icc.get", Value::Null)?;
            let placement = client.request("color.outputs.get", Value::Null)?;
            if options.json {
                print_json(&json!({
                    "outputs": placement.result["outputs"],
                    "correction": correction.result,
                    "lut": lut.result["lut"],
                    "apps": apps.result["apps"],
                    "hdr": hdr.result["outputs"],
                    "icc": icc.result["outputs"],
                }))?;
            } else {
                print_color_correction(&correction.result);
                print_desktop_lut(&lut.result);
                print_app_luts(&apps.result);
                print_hdr(&hdr.result);
                print_icc(&icc.result);
                print_look_placement(&placement.result);
            }
        }
        Command::ColorTune => {
            let response = client.request("color.tune.open", Value::Null)?;
            if options.json {
                print_json(&response.result)?;
            }
        }
        Command::AppLuts => {
            let response = client.request("color.app.lut.get", Value::Null)?;
            if options.json {
                print_json(&response.result)?;
            } else {
                print_app_luts(&response.result);
            }
        }
        Command::AppLut { app_id, path } => {
            let response = match path {
                Some(path) => {
                    let path = fs::canonicalize(path).map_err(CliError::io)?;
                    client.request(
                        "color.app.lut.load",
                        json!({"app_id": app_id, "path": path}),
                    )?
                }
                None => client.request("color.app.lut.clear", json!({"app_id": app_id}))?,
            };
            if options.json {
                print_json(&response.result)?;
            } else {
                print_app_luts(&response.result);
            }
        }
        Command::ColorLut(change) => {
            let response = match change {
                None => client.request("color.lut.get", Value::Null)?,
                Some(None) => client.request("color.lut.clear", Value::Null)?,
                Some(Some(path)) => {
                    let path = fs::canonicalize(path).map_err(CliError::io)?;
                    client.request("color.lut.load", json!({"path": path}))?
                }
            };
            if options.json {
                print_json(&response.result)?;
            } else {
                print_desktop_lut(&response.result);
            }
        }
        Command::Hdr(change) => {
            let response = match change {
                None => client.request("color.hdr.get", Value::Null)?,
                Some((output, HdrSwitch::Off)) => {
                    client.request("color.hdr.set", json!({"output": output, "enabled": false}))?
                }
                Some((output, HdrSwitch::On { white, primaries })) => {
                    let mut params = json!({"output": output, "enabled": true, "white": white});
                    if let Some(primaries) = primaries {
                        params["primaries"] = json!(primaries);
                    }
                    client.request("color.hdr.set", params)?
                }
            };
            if options.json {
                print_json(&response.result)?;
            } else {
                print_hdr(&response.result);
            }
        }
        Command::Icc(change) => {
            let response = match change {
                None => client.request("color.icc.get", Value::Null)?,
                Some((output, Some(path))) => {
                    let path = fs::canonicalize(path).map_err(CliError::io)?;
                    client.request("color.icc.set", json!({"output": output, "path": path}))?
                }
                Some((output, None)) => {
                    client.request("color.icc.set", json!({"output": output, "path": null}))?
                }
            };
            if options.json {
                print_json(&response.result)?;
            } else {
                print_icc(&response.result);
            }
        }
        Command::ColorCorrection(enabled) => {
            let response = match enabled {
                Some(enabled) => {
                    client.request("color.correction.set", json!({"enabled": enabled}))?
                }
                None => client.request("color.correction.get", Value::Null)?,
            };
            if options.json {
                print_json(&response.result)?;
            } else {
                print_color_correction(&response.result);
            }
        }
        _ => unreachable!("not a color command"),
    }
    Ok(())
}

#[path = "denialctl/setup.rs"]
mod setup;
use setup::setup_ui_workspace;

fn finish_ui_action(
    client: &mut ControlClient,
    response: ControlResult,
    expected_mode: Option<&str>,
    json_output: bool,
) -> Result<Value, CliError> {
    let initial = decode_ui_state(&response.result)?;
    validate_acknowledgement(response.id, &initial)?;
    if !initial.error.is_empty() {
        if json_output {
            print_json(&response.result)?;
        }
        return Err(CliError::new(initial.error));
    }
    let Some(expected_mode) = expected_mode else {
        return Ok(response.result);
    };
    if initial.active_mode == expected_mode && initial.operation == "idle" {
        return Ok(response.result);
    }

    let mut deadline = Instant::now() + MODE_SWITCH_TIMEOUT;
    let mut interval = POLL_INTERVAL;
    loop {
        if Instant::now() >= deadline {
            return Err(CliError::new(format!(
                "timed out waiting for UI runtime mode {expected_mode}"
            )));
        }
        thread::sleep(interval);
        let current = client.request("ui.get", Value::Null)?;
        let state = decode_ui_state(&current.result)?;
        // Plugins start once a screen is lit, however long that takes.
        interval = if state.plugin_waits_for_screen {
            deadline = Instant::now() + MODE_SWITCH_TIMEOUT;
            SCREEN_POLL_INTERVAL
        } else {
            POLL_INTERVAL
        };
        if !state.error.is_empty() {
            if json_output {
                print_json(&current.result)?;
            }
            return Err(CliError::new(state.error));
        }
        if state.active_mode == expected_mode && state.operation == "idle" {
            return Ok(current.result);
        }
    }
}

fn validate_acknowledgement(id: u64, state: &UiState) -> Result<(), CliError> {
    if u64::from(state.acknowledged_request_id) != id {
        return Err(CliError::new(format!(
            "compositor acknowledged UI request {}, expected {id}",
            state.acknowledged_request_id
        )));
    }
    Ok(())
}

fn validate_workspace(path: &Path) -> Result<PathBuf, CliError> {
    if path.as_os_str().is_empty() {
        return Err(CliError::new("Flutter workspace path must not be empty"));
    }
    let path = if path.is_absolute() {
        path.to_owned()
    } else {
        env::current_dir()
            .map_err(|error| CliError::new(format!("could not read current directory: {error}")))?
            .join(path)
    };
    let path = fs::canonicalize(&path).map_err(|error| {
        CliError::new(format!(
            "could not resolve Flutter workspace {}: {error}",
            path.display()
        ))
    })?;
    if path.to_str().is_none_or(|path| path.len() > 4096) {
        return Err(CliError::new(
            "Flutter workspace path must be valid UTF-8 and at most 4,096 bytes",
        ));
    }
    for required in ["pubspec.yaml", "lib/main.dart"] {
        let required = path.join(required);
        if !required.is_file() {
            return Err(CliError::new(format!(
                "Flutter workspace is missing {}",
                required.display()
            )));
        }
    }
    Ok(path)
}

struct ControlClient {
    socket: PathBuf,
    next_id: u32,
}

struct ControlResult {
    id: u64,
    result: Value,
}

impl ControlClient {
    fn new(socket: PathBuf) -> Self {
        Self { socket, next_id: 1 }
    }

    fn request(&mut self, method: &str, params: Value) -> Result<ControlResult, CliError> {
        validate_socket(&self.socket)?;
        let id = self.next_id;
        self.next_id = self.next_id.wrapping_add(1).max(1);
        let request = json!({
            "version": PROTOCOL_VERSION,
            "id": id,
            "method": method,
            "params": params,
        });
        let mut stream = UnixStream::connect(&self.socket).map_err(|error| {
            CliError::new(format!(
                "could not connect to {}: {error}",
                self.socket.display()
            ))
        })?;
        stream
            .set_read_timeout(Some(IO_TIMEOUT))
            .map_err(CliError::io)?;
        stream
            .set_write_timeout(Some(IO_TIMEOUT))
            .map_err(CliError::io)?;
        serde_json::to_writer(&mut stream, &request)
            .map_err(|error| CliError::new(format!("could not encode request: {error}")))?;
        stream.write_all(b"\n").map_err(CliError::io)?;
        stream.flush().map_err(CliError::io)?;

        let mut bytes = Vec::new();
        BufReader::new(stream)
            .take((MAX_RESPONSE_BYTES + 1) as u64)
            .read_to_end(&mut bytes)
            .map_err(CliError::io)?;
        if bytes.len() > MAX_RESPONSE_BYTES {
            return Err(CliError::new(
                "compositor response exceeds the 4 MiB safety limit",
            ));
        }
        let response: ResponseEnvelope = serde_json::from_slice(&bytes)
            .map_err(|error| CliError::new(format!("invalid compositor response: {error}")))?;
        if response.version != PROTOCOL_VERSION {
            return Err(CliError::new(format!(
                "compositor returned protocol version {}, expected {}",
                response.version, PROTOCOL_VERSION
            )));
        }
        if response.id != Some(u64::from(id)) {
            return Err(CliError::new(format!(
                "compositor returned response id {:?}, expected {id}",
                response.id
            )));
        }
        if !response.ok {
            let error = response.error.unwrap_or(ControlFailure {
                code: "unknown".to_owned(),
                message: "the compositor rejected the request without details".to_owned(),
            });
            return Err(CliError::new(format!("{}: {}", error.code, error.message)));
        }
        let result = response
            .result
            .ok_or_else(|| CliError::new("successful compositor response has no result"))?;
        Ok(ControlResult {
            id: u64::from(id),
            result,
        })
    }
}

#[derive(Deserialize)]
struct ResponseEnvelope {
    version: u32,
    id: Option<u64>,
    ok: bool,
    result: Option<Value>,
    error: Option<ControlFailure>,
}

#[derive(Deserialize)]
struct ControlFailure {
    code: String,
    message: String,
}

#[derive(Deserialize)]
struct UiState {
    active_mode: String,
    desired_mode: String,
    operation: String,
    developer_components_available: bool,
    workspace_valid: bool,
    auto_reload: bool,
    auto_reload_supported: bool,
    can_hot_reload: bool,
    can_hot_restart: bool,
    can_build_optimized: bool,
    can_revert: bool,
    vm_service_uri: String,
    generation: u64,
    revision: u64,
    acknowledged_request_id: u32,
    workspace: String,
    status: String,
    error: String,
    diagnostics: Vec<UiDiagnostic>,
    progress_basis_points: Option<u16>,
    /// Not sent by a deniald from before an update.
    #[serde(default)]
    plugin_waits_for_screen: bool,
}

#[derive(Deserialize)]
struct UiDiagnostic {
    severity: String,
    message: String,
    path: String,
    line: u32,
    column: u32,
}

#[derive(Deserialize)]
struct OutputState {
    serial: u64,
    outputs: Vec<Output>,
}

#[derive(Deserialize)]
struct Output {
    name: String,
    description: String,
    connected: bool,
    enabled: bool,
    powered: bool,
    x: i32,
    y: i32,
    scale: f64,
    current_mode: Option<OutputMode>,
}

#[derive(Deserialize)]
struct OutputMode {
    width: u32,
    height: u32,
    refresh_millihz: u32,
}

fn decode_ui_state(value: &Value) -> Result<UiState, CliError> {
    serde_json::from_value(value.clone())
        .map_err(|error| CliError::new(format!("invalid UI state from compositor: {error}")))
}

fn decode_output_state(value: &Value) -> Result<OutputState, CliError> {
    serde_json::from_value(value.clone())
        .map_err(|error| CliError::new(format!("invalid output state from compositor: {error}")))
}

fn print_status(ui: &UiState, outputs: &OutputState) {
    let active_outputs = outputs
        .outputs
        .iter()
        .filter(|output| output.enabled && output.powered)
        .count();
    println!("Denial");
    println!("  UI runtime       {}", mode_label(&ui.active_mode));
    if ui.desired_mode != ui.active_mode {
        println!("  Desired runtime  {}", mode_label(&ui.desired_mode));
    }
    println!("  Generation       {}", ui.generation);
    println!(
        "  Live development {}",
        if ui.developer_components_available && ui.workspace_valid {
            "ready"
        } else {
            "needs setup"
        }
    );
    println!(
        "  Outputs          {active_outputs}/{} active (serial {})",
        outputs.outputs.len(),
        outputs.serial
    );
    if !ui.status.is_empty() {
        println!("  Status           {}", ui.status);
    }
    if !ui.error.is_empty() {
        println!("  Error            {}", ui.error);
    }
}

fn print_outputs(state: &OutputState) {
    println!("Output configuration serial {}", state.serial);
    if state.outputs.is_empty() {
        println!("  No connected outputs");
        return;
    }
    for output in &state.outputs {
        let state = if !output.connected {
            "disconnected"
        } else if !output.enabled {
            "disabled"
        } else if !output.powered {
            "powered off"
        } else {
            "active"
        };
        let description = if output.description == output.name {
            String::new()
        } else {
            format!(" ({})", output.description)
        };
        match output.current_mode.as_ref() {
            Some(mode) => println!(
                "  {}{}: {} — {}×{} @ {:.3} Hz, scale {:.3}, position {},{}",
                output.name,
                description,
                state,
                mode.width,
                mode.height,
                f64::from(mode.refresh_millihz) / 1000.0,
                output.scale,
                output.x,
                output.y
            ),
            None => println!("  {}{}: {}", output.name, description, state),
        }
    }
}

fn emit_ui_result(value: &Value, json_output: bool, reject_error: bool) -> Result<(), CliError> {
    let state = decode_ui_state(value)?;
    if json_output {
        print_json(value)?;
    } else {
        print_ui(&state);
    }
    if reject_error && !state.error.is_empty() {
        return Err(CliError::new(state.error));
    }
    Ok(())
}

fn print_ui(state: &UiState) {
    println!("Flutter shell");
    println!("  Active mode      {}", mode_label(&state.active_mode));
    println!("  Desired mode     {}", mode_label(&state.desired_mode));
    println!("  Operation        {}", operation_label(&state.operation));
    println!("  Generation       {}", state.generation);
    println!("  State revision   {}", state.revision);
    println!(
        "  Workspace        {}",
        if state.workspace.is_empty() {
            "not selected"
        } else {
            &state.workspace
        }
    );
    println!(
        "  Workspace state  {}",
        if state.workspace_valid {
            "valid"
        } else {
            "not ready"
        }
    );
    println!(
        "  JIT components   {}",
        if state.developer_components_available {
            "ready"
        } else {
            "unavailable"
        }
    );
    println!(
        "  Automatic reload {}{}",
        if state.auto_reload { "on" } else { "off" },
        if state.auto_reload_supported {
            ""
        } else {
            " (not supported by this build)"
        }
    );
    println!(
        "  Actions          reload={} restart={} build={} revert={}",
        yes_no(state.can_hot_reload),
        yes_no(state.can_hot_restart),
        yes_no(state.can_build_optimized),
        yes_no(state.can_revert)
    );
    if let Some(progress) = state.progress_basis_points {
        println!("  Progress         {:.2}%", f64::from(progress) / 100.0);
    }
    if !state.vm_service_uri.is_empty() {
        println!("  VM service       {}", state.vm_service_uri);
    }
    if !state.status.is_empty() {
        println!("  Status           {}", state.status);
    }
    if !state.error.is_empty() {
        println!("  Error            {}", state.error);
    }
    for diagnostic in &state.diagnostics {
        let location = if diagnostic.path.is_empty() {
            String::new()
        } else if diagnostic.line == 0 {
            format!(" ({})", diagnostic.path)
        } else {
            format!(
                " ({}:{}:{})",
                diagnostic.path, diagnostic.line, diagnostic.column
            )
        };
        println!(
            "  Diagnostic       {}: {}{}",
            diagnostic.severity, diagnostic.message, location
        );
    }
}

fn mode_label(mode: &str) -> &str {
    match mode {
        "official_optimized" => "Official optimized",
        "custom_optimized" => "Custom optimized",
        "live_development" => "Live development",
        "unavailable" => "Unavailable",
        other => other,
    }
}

fn operation_label(operation: &str) -> &str {
    match operation {
        "idle" => "Idle",
        "validating_workspace" => "Validating workspace",
        "switching_runtime" => "Switching runtime",
        "hot_reloading" => "Hot reloading",
        "hot_restarting" => "Hot restarting",
        "building_optimized" => "Building optimized",
        "reverting" => "Reverting",
        other => other,
    }
}

fn yes_no(value: bool) -> &'static str {
    if value { "yes" } else { "no" }
}

fn print_json(value: &Value) -> Result<(), CliError> {
    serde_json::to_writer_pretty(std::io::stdout().lock(), value)
        .map_err(|error| CliError::new(format!("could not write JSON output: {error}")))?;
    println!();
    Ok(())
}

fn resolve_socket_path(explicit: Option<&Path>) -> Result<PathBuf, CliError> {
    let path = if let Some(explicit) = explicit {
        explicit.to_owned()
    } else if let Some(socket) = env::var_os("DENIAL_SOCKET") {
        PathBuf::from(socket)
    } else {
        let runtime = env::var_os("XDG_RUNTIME_DIR")
            .ok_or_else(|| CliError::new("DENIAL_SOCKET and XDG_RUNTIME_DIR are both unset"))?;
        PathBuf::from(runtime).join("denial/control.sock")
    };
    if !path.is_absolute() {
        return Err(CliError::new(format!(
            "control socket path must be absolute: {}",
            path.display()
        )));
    }
    Ok(path)
}

fn validate_socket(path: &Path) -> Result<(), CliError> {
    let metadata = fs::symlink_metadata(path).map_err(|error| {
        CliError::new(format!(
            "Denial control socket is unavailable at {}: {error}",
            path.display()
        ))
    })?;
    if !metadata.file_type().is_socket() {
        return Err(CliError::new(format!(
            "Denial control path is not a Unix socket: {}",
            path.display()
        )));
    }
    if metadata.permissions().mode() & 0o077 != 0 {
        return Err(CliError::new(format!(
            "Denial control socket has unsafe permissions: {}",
            path.display()
        )));
    }
    Ok(())
}

struct SetupTemporaryDirectory {
    path: PathBuf,
    remove: bool,
}

impl SetupTemporaryDirectory {
    fn create(parent: &Path) -> Result<Self, CliError> {
        fs::create_dir_all(parent).map_err(CliError::io)?;
        for _ in 0..128 {
            let sequence = TEMPORARY_SEQUENCE.fetch_add(1, Ordering::Relaxed);
            let path = parent.join(format!(
                ".denial-ui-setup.{}.{}",
                std::process::id(),
                sequence
            ));
            match fs::create_dir(&path) {
                Ok(()) => {
                    fs::set_permissions(&path, fs::Permissions::from_mode(0o700))
                        .map_err(CliError::io)?;
                    return Ok(Self { path, remove: true });
                }
                Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => {}
                Err(error) => return Err(CliError::io(error)),
            }
        }
        Err(CliError::new(format!(
            "could not allocate a temporary UI source directory below {}",
            parent.display()
        )))
    }

    fn path(&self) -> &Path {
        &self.path
    }

    fn preserve(&mut self) {
        self.remove = false;
    }
}

impl Drop for SetupTemporaryDirectory {
    fn drop(&mut self) {
        if self.remove {
            let _ = fs::remove_dir_all(&self.path);
        }
    }
}

#[derive(Debug)]
struct CliError {
    message: String,
}

impl CliError {
    fn new(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
        }
    }

    fn usage(message: impl Into<String>) -> Self {
        Self::new(format!("{}; run 'denialctl --help'", message.into()))
    }

    fn io(error: std::io::Error) -> Self {
        Self::new(error.to_string())
    }
}

impl fmt::Display for CliError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        self.message.fmt(formatter)
    }
}

impl Error for CliError {}

fn print_color_correction(result: &Value) {
    let enabled = result["enabled"].as_bool().unwrap_or(false);
    println!("color correction: {}", if enabled { "on" } else { "off" });
}

/// deniald reads and saves the LUT from its own working directory.
fn lut_path(argument: &OsStr) -> Result<PathBuf, CliError> {
    std::path::absolute(argument)
        .map_err(|error| CliError::usage(format!("cannot resolve {argument:?}: {error}")))
}

fn print_hdr(result: &Value) {
    let outputs = result["outputs"]
        .as_array()
        .map(Vec::as_slice)
        .unwrap_or_default();
    if outputs.is_empty() {
        println!("HDR: no HDR display");
    }
    for output in outputs {
        let name = output["output"].as_str().unwrap_or("?");
        let peak = output["max_luminance"].as_f64().unwrap_or_default();
        match output["white"].as_f64() {
            Some(white) => {
                let primaries = match output["primaries"].as_str() {
                    Some("srgb") => ", sRGB signal",
                    _ => "",
                };
                println!(
                    "HDR: {name} on, SDR white {white:.0} cd/m², peak {peak:.0} cd/m²{primaries}"
                )
            }
            None => match output["requested_white"].as_f64() {
                Some(_) => println!("HDR: {name} requested, showing SDR (see the journal)"),
                None => println!("HDR: {name} off, peak {peak:.0} cd/m²"),
            },
        }
    }
}

fn print_look_placement(result: &Value) {
    let place = |output: &Value, key: &str| match output[key].as_str() {
        Some("display") => "display hardware".to_owned(),
        Some("gpu") => format!(
            "GPU every frame ({})",
            output["reason"].as_str().unwrap_or("?")
        ),
        Some("none") => "nothing to do".to_owned(),
        _ => "not shown (the scene reaches it through another GPU)".to_owned(),
    };
    for output in result["outputs"].as_array().into_iter().flatten() {
        println!(
            "Color on {}: now {}; white balance, exposure, saturation: {}; contrast and wheels: {}; looks and vibrance: {}",
            output["output"].as_str().unwrap_or("?"),
            place(output, "now"),
            place(output, "matrix"),
            place(output, "curves"),
            place(output, "table"),
        );
    }
}

fn print_icc(result: &Value) {
    for output in result["outputs"].as_array().into_iter().flatten() {
        let name = output["output"].as_str().unwrap_or("?");
        let display = output["display"].as_str().unwrap_or("no EDID");
        let profile = &output["profile"];
        let Some(path) = profile["path"].as_str() else {
            println!("ICC: {name} ({display}) none");
            continue;
        };
        let title = profile["description"].as_str().unwrap_or(path);
        let parts = [
            ("gamut", "gamut_correction"),
            ("tone curves", "tone_curves"),
            ("calibration", "calibration"),
        ]
        .into_iter()
        .filter(|(_, key)| profile[*key].as_bool() == Some(true))
        .map(|(part, _)| part)
        .collect::<Vec<_>>();
        let mut parts = if parts.is_empty() {
            "nothing to apply".to_owned()
        } else {
            parts.join(", ")
        };
        if profile["gamut_from_table"].as_bool() == Some(true) {
            parts.push_str(" (gamut and tone curves measured from its lookup table)");
        }
        if let Some(curves) = profile["curves"].as_str() {
            let place = match curves {
                "gamma_lut" => "in the GAMMA_LUT",
                "refused" => "refused by the driver's GAMMA_LUT",
                "no_gamma_lut" => "not applied: the output has no GAMMA_LUT",
                "correction_off" => "not applied: correction is off",
                "hdr" => "not applied: the output shows HDR",
                _ => "not applied yet",
            };
            parts.push_str(&format!("; curves {place}"));
        }
        println!("ICC: {name} ({display}) {title}: {parts}");
    }
}

fn print_desktop_lut(result: &Value) {
    let lut = &result["lut"];
    match lut["size"].as_u64() {
        None => println!("desktop LUT: none"),
        Some(size) => match lut["title"].as_str() {
            Some(title) => println!("desktop LUT: {title} ({size}³)"),
            None => println!("desktop LUT: {size}³"),
        },
    }
}

fn print_app_luts(result: &Value) {
    let apps = result["apps"]
        .as_array()
        .map(Vec::as_slice)
        .unwrap_or_default();
    if apps.is_empty() {
        println!("app LUTs: none");
    }
    for app in apps {
        let size = app["size"].as_u64().unwrap_or_default();
        match app["title"].as_str() {
            Some(title) => println!(
                "app LUT: {} {title} ({size}³)",
                app["app_id"].as_str().unwrap_or("?")
            ),
            None => println!(
                "app LUT: {} ({size}³)",
                app["app_id"].as_str().unwrap_or("?")
            ),
        }
    }
}

fn print_help() {
    println!(
        "\
Usage: denialctl [--json] [--no-wait] [--socket PATH] COMMAND

Commands:
  status                         Show compositor, Flutter UI and output status
  outputs                        List the current output state
  windows [--json]               List windows, idle inhibitors and game CPU floors
  color                          Show the display color state
  color correction [on|off]      Show or switch each display's gamut correction
  color hdr                      List HDR displays and whether they show HDR
  color hdr OUTPUT on [WHITE] [srgb|bt2020]
                                 Show HDR, SDR content at WHITE cd/m² (default 203);
                                 srgb for displays that show BT.2020 PQ as sRGB
  color hdr OUTPUT off           Return the display to SDR
  color icc                      List each display's ICC profile
  color icc OUTPUT load FILE     Profile the display on OUTPUT with an ICC file;
                                 it follows the monitor to other connectors
  color icc OUTPUT clear         Remove the display's ICC profile
  color lut load FILE            Grade the desktop with a .cube 3D LUT
  color lut clear                Remove the desktop LUT
  color apps                     List the apps graded with their own LUT
  color app APP_ID lut load FILE Grade one app's windows with a .cube LUT
  color app APP_ID lut clear     Remove an app's LUT
  color tune                     Open the color tuning editor
  ui status                      Show detailed Flutter runtime state
  ui setup [PATH]                Create, prepare and start an editable Denial UI
  ui workspace PATH              Select a Flutter source workspace
  ui live on|off                 Enter or leave JIT live-development mode
  ui reload                      Request a Dart hot reload when supported
  ui restart                     Request a Dart hot restart when supported
  ui profile                     Activate the prepared AOT profile UI
  ui build                       Alias for 'ui profile'
  ui restore                     Restore the packaged optimized UI
  ui activate BUNDLE             Activate a sealed release plugin composition
  ui revert                      Restore the last working custom UI
  ui auto-reload on|off          Configure native source watching
  ui vm-service                  Print the authenticated loopback VM-service URI

Options:
  --json                         Emit stable machine-readable JSON
  --no-wait                      Return after a runtime switch is accepted
  --socket PATH                  Override DENIAL_SOCKET
  -h, --help                     Show this help
  -V, --version                  Show the denialctl version

The socket defaults to DENIAL_SOCKET, then
$XDG_RUNTIME_DIR/denial/control.sock. Commands never require Flutter UI
cooperation; 'denialctl ui restore' is the native recovery path.

'ui setup' defaults to $HOME/DenialUI, clones and verifies the version-matched
revision recorded by denial-ui-development, and never overwrites an existing
tree."
    );
}

fn print_windows(result: &Value) {
    println!("ID\tPID\tOUTPUT\tAPP ID\tTITLE\tSTATE");
    for window in result["windows"].as_array().into_iter().flatten() {
        let state = ["focused", "fullscreen", "minimized", "paused"]
            .into_iter()
            .filter(|flag| window[*flag] == true)
            .collect::<Vec<_>>()
            .join(", ");
        // Titles and app ids are client input, not terminal control sequences.
        println!(
            "{}\t{}\t{}\t{}\t{}\t{}",
            window["id"].as_str().unwrap_or("-"),
            window["pid"],
            window["output"],
            window["app_id"],
            window["title"],
            state
        );
    }
    println!("Idle inhibitors:");
    for holder in result["idle_inhibitors"].as_array().into_iter().flatten() {
        println!(
            "  {}  PID {}  window {}",
            holder["why"], holder["pid"], holder["window"]
        );
    }
    let game = &result["game"];
    if game.is_null() {
        println!("Game: none");
    } else {
        println!("Game: window {}  PID {}", game["window"], game["pid"]);
        for floor in game["floors"].as_array().into_iter().flatten() {
            println!(
                "  thread {}  CPU floor {}/1024",
                floor["tid"], floor["util_min"]
            );
        }
    }
}

#[cfg(test)]
mod windows_tests {
    use super::*;

    #[test]
    fn accepts_json_before_or_after_windows() {
        for words in [["windows", "--json"], ["--json", "windows"]] {
            let options = Options::parse(words.map(OsString::from)).unwrap();
            assert!(options.json);
            assert!(matches!(options.command, Command::Windows));
        }
        assert!(!Options::parse(["windows".into()]).unwrap().json);
        assert!(Options::parse(["windows".into(), "extra".into()]).is_err());
    }
}
