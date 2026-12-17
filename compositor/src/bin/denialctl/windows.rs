use super::*;

pub(super) fn take_json_flag(arguments: &mut Vec<OsString>) -> bool {
    if arguments.as_slice() != ["windows", "--json"] {
        return false;
    }
    arguments.pop();
    true
}

pub(super) fn execute(client: &mut ControlClient, json: bool) -> Result<(), CliError> {
    let response = client.request("windows.get", Value::Null)?;
    if json {
        return print_json(&response.result);
    }
    print_windows(&response.result);
    Ok(())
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
mod tests {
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
