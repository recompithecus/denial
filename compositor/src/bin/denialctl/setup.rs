use super::*;

pub(super) fn setup_ui_workspace(
    client: &mut ControlClient,
    options: &Options,
    destination: Option<&Path>,
) -> Result<(), CliError> {
    let template = env::var_os("DENIAL_UI_SOURCE_TEMPLATE")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| installed_path("share/denial/ui-development/workspace"));
    let remote = env::var_os("DENIAL_UI_SOURCE_REMOTE")
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| OsString::from(DENIAL_GIT_REMOTE));
    let git = env::var_os("DENIAL_UI_GIT")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .or_else(|| executable_on_path("git"))
        .unwrap_or_else(|| PathBuf::from("git"));
    let destination = resolve_setup_destination(destination)?;
    let (workspace, created) = materialize_ui_source(&template, &git, &remote, &destination)?;

    if !options.json {
        if created {
            println!(
                "Created a version-matched Denial Git checkout at {}.",
                destination.display()
            );
        } else {
            println!(
                "Keeping the existing UI source at {}; no files were overwritten.",
                destination.display()
            );
        }
        println!("Preparing the pinned live-development bundle…");
    }
    prepare_ui_workspace(&workspace, options.json)?;

    let current = client.request("ui.get", Value::Null)?;
    let current_state = decode_ui_state(&current.result)?;
    if current_state.active_mode == "live_development"
        || current_state.desired_mode == "live_development"
    {
        let response = client.request("ui.live.disable", Value::Null)?;
        finish_ui_action(client, response, Some("official_optimized"), false)?;
    }

    let response = client.request(
        "ui.workspace.set",
        json!({"path": workspace.to_string_lossy()}),
    )?;
    finish_ui_action(client, response, None, false)?;

    let response = client.request("ui.live.enable", Value::Null)?;
    let result = finish_ui_action(client, response, Some("live_development"), false)?;
    if options.json {
        print_json(&json!({
            "created": created,
            "source_root": destination,
            "workspace": workspace,
            "ui": result,
        }))?;
    } else {
        println!(
            "\nDenial live UI development is ready.\n  Source: {}\n  Flutter workspace: {}\n\nOpen the Flutter workspace in VSCodium and start “Attach to Denial live UI”.",
            destination.display(),
            workspace.display()
        );
    }
    Ok(())
}

fn resolve_setup_destination(explicit: Option<&Path>) -> Result<PathBuf, CliError> {
    let destination = if let Some(explicit) = explicit {
        if explicit.as_os_str().is_empty() {
            return Err(CliError::new("UI source destination must not be empty"));
        }
        if explicit.is_absolute() {
            explicit.to_owned()
        } else {
            env::current_dir().map_err(CliError::io)?.join(explicit)
        }
    } else {
        let home = env::var_os("HOME")
            .filter(|value| !value.is_empty())
            .map(PathBuf::from)
            .filter(|path| path.is_absolute())
            .ok_or_else(|| {
                CliError::new("HOME must be an absolute path when ui setup has no destination")
            })?;
        home.join("DenialUI")
    };
    lexical_absolute(&destination)
}

fn lexical_absolute(path: &Path) -> Result<PathBuf, CliError> {
    if !path.is_absolute() {
        return Err(CliError::new(format!(
            "path must be absolute: {}",
            path.display()
        )));
    }
    let mut normalized = PathBuf::from("/");
    for component in path.components() {
        match component {
            Component::RootDir => {}
            Component::Normal(value) => normalized.push(value),
            Component::CurDir => {}
            Component::ParentDir => {
                if !normalized.pop() {
                    return Err(CliError::new(format!(
                        "path escapes the filesystem root: {}",
                        path.display()
                    )));
                }
            }
            Component::Prefix(_) => {
                return Err(CliError::new("Windows path prefixes are unsupported"));
            }
        }
    }
    if normalized == Path::new("/") || normalized.file_name().is_none() {
        return Err(CliError::new(
            "UI source destination must name a directory below the filesystem root",
        ));
    }
    Ok(normalized)
}

fn materialize_ui_source(
    template: &Path,
    git: &Path,
    remote: &OsStr,
    destination: &Path,
) -> Result<(PathBuf, bool), CliError> {
    let expected_marker = validate_source_template(template)?;
    validate_git_tool(git)?;
    match fs::symlink_metadata(destination) {
        Ok(metadata) => {
            if !metadata.file_type().is_dir() {
                return Err(CliError::new(format!(
                    "UI source destination already exists and is not a directory: {}",
                    destination.display()
                )));
            }
            let workspace = discover_workspace_root(destination, Some(&expected_marker))?;
            validate_git_checkout(git, destination)?;
            return Ok((workspace, false));
        }
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {}
        Err(error) => return Err(CliError::io(error)),
    }

    let parent = destination
        .parent()
        .ok_or_else(|| CliError::new("UI source destination has no parent directory"))?;
    fs::create_dir_all(parent).map_err(CliError::io)?;
    let mut staging = SetupTemporaryDirectory::create(parent)?;
    checkout_source_remote(
        git,
        remote,
        staging.path(),
        &expected_marker.source_ref,
        &expected_marker.source_revision,
    )?;
    copy_source_tree(template, staging.path())?;
    validate_git_checkout(git, staging.path())?;
    fs::set_permissions(staging.path(), fs::Permissions::from_mode(0o755)).map_err(CliError::io)?;
    fs::rename(staging.path(), destination).map_err(|error| {
        CliError::new(format!(
            "could not install the editable UI source at {}: {error}",
            destination.display()
        ))
    })?;
    staging.preserve();
    Ok((
        discover_workspace_root(destination, Some(&expected_marker))?,
        true,
    ))
}

fn validate_source_template(path: &Path) -> Result<UiSourceMarker, CliError> {
    let metadata = fs::symlink_metadata(path).map_err(|error| {
        CliError::new(format!(
            "the version-matched UI source is unavailable at {}: {error}; install denial-ui-development",
            path.display()
        ))
    })?;
    if !metadata.file_type().is_dir() {
        return Err(CliError::new(format!(
            "UI source template is not a directory: {}",
            path.display()
        )));
    }
    let marker = read_source_marker(path)?;
    validate_workspace(&workspace_from_source_marker(path, &marker)?)?;
    Ok(marker)
}

fn discover_workspace_root(
    path: &Path,
    expected_marker: Option<&UiSourceMarker>,
) -> Result<PathBuf, CliError> {
    if path.join(UI_SOURCE_MARKER).is_file() {
        let marker = read_source_marker(path)?;
        if let Some(expected) = expected_marker
            && (marker.ui_development_api != expected.ui_development_api
                || marker.flutter_generation != expected.flutter_generation)
        {
            return Err(CliError::new(format!(
                "existing UI source at {} belongs to an incompatible Denial development generation; choose a new destination and no files will be overwritten",
                path.display()
            )));
        }
        return validate_workspace(&workspace_from_source_marker(path, &marker)?);
    }
    let nested = path.join("dart_shell");
    if workspace_shape_is_valid(&nested) {
        return validate_workspace(&nested);
    }
    if workspace_shape_is_valid(path) {
        return validate_workspace(path);
    }
    Err(CliError::new(format!(
        "existing destination {} is not a Denial UI source tree; no files were changed",
        path.display()
    )))
}

#[derive(Deserialize)]
struct UiSourceMarker {
    schema_version: u32,
    ui_development_api: u32,
    flutter_generation: String,
    source_ref: String,
    source_revision: String,
    workspace: String,
}

fn read_source_marker(root: &Path) -> Result<UiSourceMarker, CliError> {
    let marker_path = root.join(UI_SOURCE_MARKER);
    let metadata = fs::symlink_metadata(&marker_path).map_err(|error| {
        CliError::new(format!(
            "UI source template marker is missing at {}: {error}",
            marker_path.display()
        ))
    })?;
    if !metadata.file_type().is_file() || metadata.len() > MAX_SOURCE_MARKER_BYTES as u64 {
        return Err(CliError::new(format!(
            "UI source template marker is not a bounded regular file: {}",
            marker_path.display()
        )));
    }
    let marker: UiSourceMarker = serde_json::from_slice(
        &fs::read(&marker_path).map_err(CliError::io)?,
    )
    .map_err(|error| CliError::new(format!("invalid UI source template marker: {error}")))?;
    if marker.schema_version != 1 {
        return Err(CliError::new(format!(
            "unsupported UI source template schema {}",
            marker.schema_version
        )));
    }
    if marker.ui_development_api != 1 || marker.flutter_generation.is_empty() {
        return Err(CliError::new(
            "UI source template marker identifies an unsupported development generation",
        ));
    }
    if marker.source_revision.len() != 40
        || !marker
            .source_revision
            .bytes()
            .all(|byte| byte.is_ascii_hexdigit())
    {
        return Err(CliError::new(
            "UI source template marker contains an invalid Git revision",
        ));
    }
    if marker.source_ref.is_empty()
        || marker.source_ref.len() > 255
        || marker.source_ref.starts_with('-')
        || !marker
            .source_ref
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'/' | b'-'))
    {
        return Err(CliError::new(
            "UI source template marker contains an invalid Git ref",
        ));
    }
    Ok(marker)
}

fn workspace_from_source_marker(root: &Path, marker: &UiSourceMarker) -> Result<PathBuf, CliError> {
    let relative = Path::new(&marker.workspace);
    if relative.as_os_str().is_empty()
        || relative.is_absolute()
        || relative
            .components()
            .any(|component| !matches!(component, Component::Normal(_)))
    {
        return Err(CliError::new(
            "UI source template marker contains an unsafe workspace path",
        ));
    }
    Ok(root.join(relative))
}

fn workspace_shape_is_valid(path: &Path) -> bool {
    path.is_dir() && path.join("pubspec.yaml").is_file() && path.join("lib/main.dart").is_file()
}

fn validate_git_tool(git: &Path) -> Result<(), CliError> {
    let metadata = fs::symlink_metadata(git).map_err(|error| {
        CliError::new(format!(
            "Git is unavailable at {}: {error}; install denial-ui-development",
            git.display()
        ))
    })?;
    if !metadata.file_type().is_file() || metadata.permissions().mode() & 0o111 == 0 {
        return Err(CliError::new(format!(
            "Git is not an executable regular file: {}",
            git.display()
        )));
    }
    Ok(())
}

fn checkout_source_remote(
    git: &Path,
    remote: &OsStr,
    destination: &Path,
    source_ref: &str,
    revision: &str,
) -> Result<(), CliError> {
    let mut clone = git_command(git);
    clone
        .args(["clone", "--quiet", "--no-checkout", "--branch"])
        .arg(source_ref)
        .args(["--template=", "--"])
        .arg(remote)
        .arg(destination);
    run_git(
        &mut clone,
        "could not clone the version-matched Denial source",
    )?;

    let mut checkout = git_command(git);
    checkout
        .arg("-C")
        .arg(destination)
        .args(["checkout", "--quiet", "-B", "main", revision]);
    run_git(
        &mut checkout,
        "could not check out the version-matched Denial revision",
    )?;

    for (key, value) in [
        ("branch.main.remote", "origin"),
        ("branch.main.merge", "refs/heads/main"),
    ] {
        let mut config = git_command(git);
        config
            .arg("-C")
            .arg(destination)
            .args(["config", "--local", key, value]);
        run_git(&mut config, "could not configure the Denial Git checkout")?;
    }

    let mut head = git_command(git);
    head.arg("-C")
        .arg(destination)
        .args(["rev-parse", "--verify", "HEAD"]);
    let actual = run_git(&mut head, "could not verify the Denial Git checkout")?;
    if actual.trim() != revision {
        return Err(CliError::new(format!(
            "cloned Denial checkout resolved to {}, expected {revision}",
            actual.trim()
        )));
    }
    Ok(())
}

fn validate_git_checkout(git: &Path, root: &Path) -> Result<(), CliError> {
    let mut command = git_command(git);
    command
        .arg("-C")
        .arg(root)
        .args(["rev-parse", "--show-toplevel"]);
    let top_level = run_git(&mut command, "UI source is not a valid Git checkout")?;
    let top_level = fs::canonicalize(top_level.trim()).map_err(CliError::io)?;
    let expected = fs::canonicalize(root).map_err(CliError::io)?;
    if top_level != expected {
        return Err(CliError::new(format!(
            "UI source at {} is nested inside a different Git checkout; no files were changed",
            root.display()
        )));
    }
    Ok(())
}

fn git_command(git: &Path) -> ProcessCommand {
    let mut command = ProcessCommand::new(git);
    command
        .env("GIT_CONFIG_NOSYSTEM", "1")
        .env("GIT_CONFIG_GLOBAL", "/dev/null")
        .env("GIT_TERMINAL_PROMPT", "0")
        .env_remove("GIT_DIR")
        .env_remove("GIT_WORK_TREE")
        .env_remove("GIT_INDEX_FILE")
        .env_remove("GIT_OBJECT_DIRECTORY")
        .env_remove("GIT_ALTERNATE_OBJECT_DIRECTORIES")
        .env_remove("GIT_COMMON_DIR");
    command
}

fn run_git(command: &mut ProcessCommand, context: &str) -> Result<String, CliError> {
    let output = command
        .output()
        .map_err(|error| CliError::new(format!("{context}: {error}")))?;
    if output.status.success() {
        return Ok(String::from_utf8_lossy(&output.stdout).trim().to_owned());
    }
    let details = bounded_tool_output(&output.stderr, &output.stdout);
    Err(CliError::new(format!(
        "{context}: {}{}",
        output.status,
        if details.is_empty() {
            String::new()
        } else {
            format!(": {details}")
        }
    )))
}

fn copy_source_tree(source: &Path, destination: &Path) -> Result<(), CliError> {
    let metadata = fs::symlink_metadata(source).map_err(CliError::io)?;
    if metadata.file_type().is_symlink() {
        return Err(CliError::new(format!(
            "UI source template contains a symbolic link: {}",
            source.display()
        )));
    }
    if metadata.file_type().is_dir() {
        if let Ok(target) = fs::symlink_metadata(destination)
            && !target.file_type().is_dir()
        {
            return Err(CliError::new(format!(
                "Git checkout contains an unsafe source target: {}",
                destination.display()
            )));
        }
        fs::create_dir_all(destination).map_err(CliError::io)?;
        fs::set_permissions(destination, fs::Permissions::from_mode(0o755))
            .map_err(CliError::io)?;
        let mut entries = fs::read_dir(source)
            .map_err(CliError::io)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(CliError::io)?;
        entries.sort_by_key(|entry| entry.file_name());
        for entry in entries {
            copy_source_tree(&entry.path(), &destination.join(entry.file_name()))?;
        }
        return Ok(());
    }
    if !metadata.file_type().is_file() {
        return Err(CliError::new(format!(
            "UI source template contains a special file: {}",
            source.display()
        )));
    }
    let parent = destination
        .parent()
        .ok_or_else(|| CliError::new("UI source copy destination has no parent directory"))?;
    fs::create_dir_all(parent).map_err(CliError::io)?;
    if let Ok(target) = fs::symlink_metadata(destination)
        && !target.file_type().is_file()
    {
        return Err(CliError::new(format!(
            "Git checkout contains an unsafe source target: {}",
            destination.display()
        )));
    }
    fs::copy(source, destination).map_err(CliError::io)?;
    let mode = if metadata.permissions().mode() & 0o111 == 0 {
        0o644
    } else {
        0o755
    };
    fs::set_permissions(destination, fs::Permissions::from_mode(mode)).map_err(CliError::io)
}

fn prepare_ui_workspace(workspace: &Path, capture_output: bool) -> Result<(), CliError> {
    let tool = env::var_os("DENIAL_DEVELOPMENT_TOOL")
        .filter(|value| !value.is_empty())
        .or_else(|| env::var_os("DENIAL_UI_TOOL").filter(|value| !value.is_empty()))
        .map(PathBuf::from)
        .unwrap_or_else(|| installed_sibling("denial-ui"));
    let metadata = fs::symlink_metadata(&tool).map_err(|error| {
        CliError::new(format!(
            "Denial UI development tool is unavailable at {}: {error}; install denial-ui-development",
            tool.display()
        ))
    })?;
    if !metadata.file_type().is_file() || metadata.permissions().mode() & 0o111 == 0 {
        return Err(CliError::new(format!(
            "Denial UI development tool is not an executable regular file: {}",
            tool.display()
        )));
    }
    let mut command = ProcessCommand::new(tool);
    command.arg("prepare").arg(workspace);
    if capture_output {
        let output = command
            .output()
            .map_err(|error| CliError::new(format!("could not start denial-ui: {error}")))?;
        if output.status.success() {
            return Ok(());
        }
        let details = bounded_tool_output(&output.stderr, &output.stdout);
        return Err(CliError::new(format!(
            "denial-ui prepare failed with {}{}",
            output.status,
            if details.is_empty() {
                String::new()
            } else {
                format!(": {details}")
            }
        )));
    }
    let status = command
        .status()
        .map_err(|error| CliError::new(format!("could not start denial-ui: {error}")))?;
    if status.success() {
        Ok(())
    } else {
        Err(CliError::new(format!(
            "denial-ui prepare failed with {status}"
        )))
    }
}

fn bounded_tool_output(primary: &[u8], fallback: &[u8]) -> String {
    let bytes = if primary.iter().any(|byte| !byte.is_ascii_whitespace()) {
        primary
    } else {
        fallback
    };
    let start = bytes.len().saturating_sub(MAX_TOOL_OUTPUT_BYTES);
    String::from_utf8_lossy(&bytes[start..]).trim().to_owned()
}
