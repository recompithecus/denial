use std::fs;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::UnixStream;

use super::*;

fn owned(value: Value<'_>) -> OwnedValue {
    OwnedValue::try_from(value).unwrap()
}

fn options(entries: Vec<(&str, Value<'static>)>) -> HashMap<String, OwnedValue> {
    entries
        .into_iter()
        .map(|(key, value)| (key.to_owned(), owned(value)))
        .collect()
}

fn images() -> Filter {
    (
        "Images".to_owned(),
        vec![(GLOB, "*.png".to_owned()), (MIME, "image/jpeg".to_owned())],
    )
}

fn all_files() -> Filter {
    ("All files".to_owned(), vec![(GLOB, "*".to_owned())])
}

fn flatten() -> Choice {
    (
        "flatten".to_owned(),
        "Flatten layers".to_owned(),
        Vec::new(),
        "false".to_owned(),
    )
}

fn size() -> Choice {
    (
        "size".to_owned(),
        "Size".to_owned(),
        vec![
            ("full".to_owned(), "Full size".to_owned()),
            ("half".to_owned(), "Half".to_owned()),
        ],
        "full".to_owned(),
    )
}

fn answer(paths: &[&str], choices: Json, filter: Option<u64>) -> Outcome {
    let message = json!({"type": "answer", "grant": true, "paths": paths, "choices": choices, "filter": filter});
    let selected = message["choices"]
        .as_object()
        .map(|choices| {
            choices
                .iter()
                .filter_map(|(id, value)| Some((id.clone(), value.as_str()?.to_owned())))
                .collect()
        })
        .unwrap_or_default();
    Outcome::Answered {
        granted: true,
        selected,
        message,
    }
}

fn uris(results: &HashMap<String, OwnedValue>) -> Vec<String> {
    Vec::<String>::try_from(results["uris"].clone()).unwrap()
}

#[test]
fn open_reads_every_option() {
    let asked = asked(
        Mode::Open,
        "org.example.Markup",
        "Open",
        &options(vec![
            ("accept_label", Value::from("_Open")),
            ("modal", Value::from(false)),
            ("multiple", Value::from(true)),
            ("directory", Value::from(false)),
            ("filters", Value::from(vec![images(), all_files()])),
            ("current_filter", Value::from(all_files())),
            ("choices", Value::from(vec![flatten(), size()])),
            ("current_folder", Value::from(b"/home/simon/Pictures\0".to_vec())),
        ]),
    );
    let request = &asked.request;
    assert_eq!(request["type"], "request");
    assert_eq!(request["schema"], 1);
    assert_eq!(request["mode"], "open");
    assert_eq!(request["appId"], "org.example.Markup");
    assert_eq!(request["title"], "Open");
    assert_eq!(request["acceptLabel"], "_Open");
    assert_eq!(request["modal"], false);
    assert_eq!(request["multiple"], true);
    assert_eq!(request["directory"], false);
    assert_eq!(request["currentFilter"], 1);
    assert_eq!(request["filters"][0]["name"], "Images");
    assert_eq!(
        request["filters"][0]["patterns"],
        json!([{"kind": "glob", "value": "*.png"}, {"kind": "mime", "value": "image/jpeg"}])
    );
    assert_eq!(request["choices"][0]["id"], "flatten");
    assert_eq!(request["choices"][0]["options"], json!([]));
    assert_eq!(request["choices"][1]["options"][1]["label"], "Half");
    assert_eq!(request["choices"][1]["initial"], "full");
    assert_eq!(request["currentFolder"], "/home/simon/Pictures");
    assert!(asked.multiple);
}

#[test]
fn an_open_call_without_options_takes_the_defaults() {
    let asked = asked(Mode::Open, "", "Open", &HashMap::new());
    let request = &asked.request;
    assert_eq!(request["modal"], true);
    assert_eq!(request["multiple"], false);
    assert_eq!(request["directory"], false);
    assert_eq!(request["filters"], json!([]));
    assert_eq!(request["currentFilter"], Json::Null);
    assert_eq!(request["currentFolder"], Json::Null);
}

#[test]
fn save_reads_its_name_folder_and_file() {
    let asked = asked(
        Mode::Save,
        "org.example.Markup",
        "Save a copy",
        &options(vec![
            ("current_name", Value::from("shot-marked.png")),
            ("current_folder", Value::from(b"/home/simon/Pictures".to_vec())),
            ("current_file", Value::from(b"/home/simon/Pictures/shot.png\0".to_vec())),
            // Not for saving: left out.
            ("multiple", Value::from(true)),
            ("directory", Value::from(true)),
        ]),
    );
    let request = &asked.request;
    assert_eq!(request["mode"], "save");
    assert_eq!(request["currentName"], "shot-marked.png");
    assert_eq!(request["currentFolder"], "/home/simon/Pictures");
    assert_eq!(request["currentFile"], "/home/simon/Pictures/shot.png");
    assert_eq!(request["multiple"], false);
    assert_eq!(request["directory"], false);
}

#[test]
fn save_files_reads_its_names_with_and_without_the_nul() {
    let files: Vec<Vec<u8>> = vec![
        b"IMG_1.jpg\0".to_vec(),
        b"IMG_2.jpg".to_vec(),
        b"../escape\0".to_vec(),
        b"..\0".to_vec(),
        vec![0xff, 0xfe, 0],
    ];
    let asked = asked(
        Mode::SaveFiles,
        "com.beeper.Beeper",
        "Save attachments",
        &options(vec![
            ("files", Value::from(files)),
            ("current_folder", Value::from(b"/home/simon/Downloads\0".to_vec())),
            ("filters", Value::from(vec![images()])),
        ]),
    );
    assert_eq!(asked.files, ["IMG_1.jpg", "IMG_2.jpg"]);
    assert_eq!(asked.request["files"], json!(["IMG_1.jpg", "IMG_2.jpg"]));
    assert_eq!(asked.request["mode"], "saveFiles");
    // Saving into a folder takes no filters.
    assert_eq!(asked.request["filters"], json!([]));
}

#[test]
fn byte_paths_are_absolute_utf8_with_or_without_the_nul() {
    assert_eq!(absolute_path(b"/home/simon\0").as_deref(), Some("/home/simon"));
    assert_eq!(absolute_path(b"/home/simon").as_deref(), Some("/home/simon"));
    assert_eq!(absolute_path(b"/\0\0").as_deref(), Some("/"));
    assert_eq!(absolute_path(b"relative/path\0"), None);
    assert_eq!(absolute_path(b"\0"), None);
    assert_eq!(absolute_path(&[b'/', 0xff, 0]), None);
}

#[test]
fn a_current_filter_outside_the_list_joins_it() {
    let asked = asked(
        Mode::Save,
        "",
        "Save",
        &options(vec![
            ("filters", Value::from(vec![images()])),
            ("current_filter", Value::from(all_files())),
        ]),
    );
    assert_eq!(asked.filters, [images(), all_files()]);
    assert_eq!(asked.request["currentFilter"], 1);
}

#[test]
fn the_picked_filter_round_trips() {
    let asked = asked(
        Mode::Open,
        "",
        "Open",
        &options(vec![("filters", Value::from(vec![images(), all_files()]))]),
    );
    let (response, results) = reply(&asked, answer(&["/a.png"], json!({}), Some(0)));
    assert_eq!(response, RESPONSE_GRANTED);
    let filter = Filter::try_from(results["current_filter"].clone()).unwrap();
    assert_eq!(filter, images());
    // An index past the list returns no filter.
    let (_, results) = reply(&asked, answer(&["/a.png"], json!({}), Some(5)));
    assert!(!results.contains_key("current_filter"));
}

#[test]
fn boolean_choices_answer_true_or_false() {
    let asked = asked(
        Mode::Save,
        "",
        "Save",
        &options(vec![("choices", Value::from(vec![flatten(), size()]))]),
    );
    let read = |choices: Json| {
        let (_, results) = reply(&asked, answer(&["/home/simon/a.png"], choices, None));
        Vec::<(String, String)>::try_from(results["choices"].clone()).unwrap()
    };
    assert_eq!(
        read(json!({"flatten": "true", "size": "half"})),
        [
            ("flatten".to_owned(), "true".to_owned()),
            ("size".to_owned(), "half".to_owned())
        ]
    );
    // Unanswered or not a value the choice has: as the app set it.
    assert_eq!(
        read(json!({"flatten": "yes", "size": "huge"})),
        [
            ("flatten".to_owned(), "false".to_owned()),
            ("size".to_owned(), "full".to_owned())
        ]
    );
}

#[test]
fn paths_become_file_uris() {
    assert_eq!(
        file_uri("/home/simon/My Pictures/a#1%.png").as_deref(),
        Some("file:///home/simon/My%20Pictures/a%231%25.png")
    );
    assert_eq!(
        file_uri("/home/simon/caf\u{e9}").as_deref(),
        Some("file:///home/simon/caf%C3%A9")
    );
    assert_eq!(file_uri("/").as_deref(), Some("file:///"));
    assert_eq!(file_uri("relative"), None);
    assert_eq!(file_uri("/home/../etc"), None);
    assert_eq!(file_uri("/home/./simon"), None);
    assert_eq!(file_uri("/home//simon"), None);
}

#[test]
fn an_answer_has_as_many_files_as_the_call_takes() {
    let one = asked(Mode::Open, "", "Open", &HashMap::new());
    let (response, results) = reply(&one, answer(&["/a", "/b"], json!({}), None));
    assert_eq!((response, results.len()), (RESPONSE_ENDED, 0));
    let (response, results) = reply(&one, answer(&["/a"], json!({}), None));
    assert_eq!(response, RESPONSE_GRANTED);
    assert_eq!(uris(&results), ["file:///a"]);
    assert!(!results.contains_key("choices"));

    let many = asked(
        Mode::Open,
        "",
        "Open",
        &options(vec![("multiple", Value::from(true))]),
    );
    let (response, results) = reply(&many, answer(&["/a", "/b"], json!({}), None));
    assert_eq!(response, RESPONSE_GRANTED);
    assert_eq!(uris(&results), ["file:///a", "file:///b"]);
    let (response, _) = reply(&many, answer(&[], json!({}), None));
    assert_eq!(response, RESPONSE_ENDED);
    // A path it cannot normalize ends the call rather than drop a file.
    let (response, _) = reply(&many, answer(&["/a", "b"], json!({}), None));
    assert_eq!(response, RESPONSE_ENDED);

    let files = asked(
        Mode::SaveFiles,
        "",
        "Save",
        &options(vec![(
            "files",
            Value::from(vec![b"a.jpg\0".to_vec(), b"b.jpg\0".to_vec()]),
        )]),
    );
    let (response, _) = reply(&files, answer(&["/d/a.jpg"], json!({}), None));
    assert_eq!(response, RESPONSE_ENDED);
    let (response, results) = reply(&files, answer(&["/d/a (1).jpg", "/d/b.jpg"], json!({}), None));
    assert_eq!(response, RESPONSE_GRANTED);
    assert_eq!(uris(&results), ["file:///d/a%20%281%29.jpg", "file:///d/b.jpg"]);
}

#[test]
fn cancel_and_a_gone_dialog_answer_as_the_portal_says() {
    let asked = asked(Mode::Open, "", "Open", &HashMap::new());
    let cancelled = Outcome::Answered {
        granted: false,
        selected: HashMap::new(),
        message: json!({"type": "cancel"}),
    };
    assert_eq!(reply(&asked, cancelled).0, RESPONSE_DENIED);
    assert_eq!(reply(&asked, Outcome::Ended).0, RESPONSE_ENDED);
}

const TEST_SERVICE: &str = "org.freedesktop.impl.portal.desktop.denial.filetest";

/// Stands in for the dialog: the bus test starts this test binary as the
/// dialog program. It saves each file into the folder the request names,
/// the first one renamed, and turns the boolean on.
#[test]
fn stand_in_file_chooser() {
    let (Some(path), Some(token)) = (
        std::env::var_os("DENIAL_ACCESS_SOCKET"),
        std::env::var("DENIAL_ACCESS_TOKEN").ok(),
    ) else {
        return;
    };
    let mut stream = UnixStream::connect(path).unwrap();
    writeln!(stream, "{}", json!({"type": "hello", "token": token})).unwrap();
    let mut request = String::new();
    BufReader::new(stream.try_clone().unwrap())
        .read_line(&mut request)
        .unwrap();
    let request: Json = serde_json::from_str(&request).unwrap();
    assert_eq!(request["mode"], "saveFiles");
    let folder = request["currentFolder"].as_str().unwrap();
    let paths: Vec<String> = request["files"]
        .as_array()
        .unwrap()
        .iter()
        .enumerate()
        .map(|(ix, name)| {
            let name = name.as_str().unwrap();
            if ix == 0 {
                format!("{folder}/{name} (1)")
            } else {
                format!("{folder}/{name}")
            }
        })
        .collect();
    writeln!(
        stream,
        "{}",
        json!({"type": "answer", "grant": true, "paths": paths, "choices": {"flatten": "true"}})
    )
    .unwrap();
    // The backend ends this process once it has the answer.
    let _ = stream.read(&mut [0; 1]);
}

#[test]
fn saves_files_through_the_dialog() {
    if std::env::var_os("DENIAL_PORTAL_TEST_BUS").is_none() {
        return;
    }
    let folder = tempfile::tempdir().unwrap();
    let runner = folder.path().join("polkit");
    fs::write(
        &runner,
        format!(
            "#!/bin/sh\nexec '{}' --exact file_chooser::tests::stand_in_file_chooser --nocapture\n",
            std::env::current_exe().unwrap().display()
        ),
    )
    .unwrap();
    fs::set_permissions(&runner, fs::Permissions::from_mode(0o755)).unwrap();
    let _server = zbus::blocking::connection::Builder::session()
        .and_then(|builder| builder.name(TEST_SERVICE))
        .and_then(|builder| {
            builder.serve_at(
                "/org/freedesktop/portal/desktop",
                FileChooserInterface {
                    dialog: runner.clone(),
                },
            )
        })
        .and_then(zbus::blocking::connection::Builder::build)
        .expect("serve FileChooser on the private bus");
    let client = zbus::blocking::Connection::session().unwrap();
    let options = HashMap::from([
        (
            "files",
            Value::from(vec![b"a.jpg\0".to_vec(), b"b.jpg\0".to_vec()]),
        ),
        ("current_folder", Value::from(b"/tmp/saved\0".to_vec())),
        ("choices", Value::from(vec![flatten()])),
    ]);
    let handle = "/org/freedesktop/portal/desktop/request/test/files";
    let reply = client
        .call_method(
            Some(TEST_SERVICE),
            "/org/freedesktop/portal/desktop",
            Some("org.freedesktop.impl.portal.FileChooser"),
            "SaveFiles",
            &(
                zbus::zvariant::ObjectPath::try_from(handle).unwrap(),
                "com.beeper.Beeper",
                "",
                "Save attachments",
                options,
            ),
        )
        .expect("save through the file chooser");
    let (response, results): (u32, HashMap<String, OwnedValue>) =
        reply.body().deserialize().unwrap();
    assert_eq!(response, RESPONSE_GRANTED);
    assert_eq!(
        uris(&results),
        ["file:///tmp/saved/a.jpg%20%281%29", "file:///tmp/saved/b.jpg"]
    );
    let choices = Vec::<(String, String)>::try_from(results["choices"].clone()).unwrap();
    assert_eq!(choices, [("flatten".to_owned(), "true".to_owned())]);
}
