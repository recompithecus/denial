use super::*;

#[test]
fn recognizes_toolkit_frame_threads_including_truncated_names() {
    let extra = vec!["MyRender".to_owned()];
    for name in [
        "io.flutter.ui",
        "io.flutter.rast",
        "io.flutter.1.ui",
        "io.flutter.1.ra",
        "firefox:gdrv0",
        "deniald:gdrv0",
        "Renderer",
        "QSGRenderThread",
        "MyRender",
    ] {
        assert!(frame_thread_name(name, &extra), "{name}");
    }
    for name in [
        "io.flutter.io",
        "io.flutter.plat",
        "io.flutter.1.io",
        "io.flutter.r",
        "io.worker.1",
        "gdrv0",
        "DartWorker",
        "firefox",
    ] {
        assert!(!frame_thread_name(name, &extra), "{name}");
    }
}

#[test]
fn a_looping_animation_past_its_limit_schedules_no_wakeup() {
    let mut worker = Worker::new(Config::from_lookup(|_| None));
    worker.animation(true);
    assert!(worker.next_deadline().is_some());
    worker.animation = Some(Instant::now() - ANIMATION_LIMIT);
    assert_eq!(worker.next_deadline(), None);
    worker.animation(false);
    assert!(
        worker
            .next_deadline()
            .is_some_and(|hold| hold > Instant::now())
    );
}

#[test]
fn parses_stat_with_spaces_and_parentheses_in_the_name() {
    let stat =
        "4242 (Web (Content) x) S 17 4242 4242 0 -1 4194560 1 0 0 0 0 0 0 0 20 0 9 0 123456 0 0";
    let (comm, fields) = parse_stat(stat).unwrap();
    assert_eq!(comm, "Web (Content) x");
    assert_eq!(fields.ppid, 17);
    assert_eq!(fields.start, 123456);
}

#[test]
fn parse_stat_handles_boundaries_and_malformed_input() {
    // Exactly 20 fields after ')': index 1 (ppid) and index 19 (start).
    let exact = "7 (a) R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 99999";
    let (comm, fields) = parse_stat(exact).unwrap();
    assert_eq!(comm, "a");
    assert_eq!(fields.ppid, 1);
    assert_eq!(fields.start, 99999);

    let empty_comm = "7 () R 42 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 555";
    let (comm, fields) = parse_stat(empty_comm).unwrap();
    assert_eq!(comm, "");
    assert_eq!(fields.ppid, 42);
    assert_eq!(fields.start, 555);

    for invalid in [
        // Truncated to 19 fields after ')': missing start time (index 19).
        "7 (a) R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18",
        // Missing or inverted parentheses.
        "7 a R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 99999",
        "7 )a( R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 99999",
        // Non-numeric ppid or start time.
        "7 (a) R nope 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 99999",
        "7 (a) R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 nope",
    ] {
        assert!(parse_stat(invalid).is_none(), "{invalid}");
    }
}

#[test]
fn thread_ids_lists_this_process_threads() {
    let pid = std::process::id() as libc::pid_t;
    // SAFETY: gettid has no arguments and cannot fail.
    let tid = unsafe { libc::syscall(libc::SYS_gettid) } as libc::pid_t;
    assert!(thread_ids(pid).contains(&tid));
}

#[test]
fn exit_check_is_throttled_on_game_events_by_configured_demote_delay() {
    let _ = epoch();
    let current = Process::identify(std::process::id() as libc::pid_t).unwrap();
    let exited = Process {
        pid: current.pid,
        start: current.start.wrapping_add(1),
    };
    assert!(!exited.alive());

    // Configured demote delay longer than DEFAULT_DEMOTE_DELAY (5000 ms vs 2000 ms).
    let mut worker = Worker::new(Config::from_lookup(|key| match key {
        "DENIAL_CPU_HINTS" => Some("0".to_owned()),
        "DENIAL_GPU_HINTS" => Some("0".to_owned()),
        "DENIAL_CPU_HINTS_HOLD_MS" => Some("0".to_owned()),
        "DENIAL_CPU_HINTS_DEMOTE_MS" => Some("5000".to_owned()),
        _ => None,
    }));
    assert_eq!(worker.config.demote_delay, Duration::from_millis(5000));

    worker.expire();
    let t0 = worker.last_exit_check.unwrap();
    worker.demoted.insert(exited, Vec::new());
    worker.pending.push((exited, t0));
    worker.boosting = true;

    // High-frequency GameFrame throttles release_exited() while still
    // expiring interaction boost and pending demotions.
    worker.step(Event::GameFrame {
        key: 1,
        at: Instant::now(),
        refresh: Duration::from_millis(16),
        rate: None,
    });
    assert!(!worker.boosting);
    assert!(worker.pending.is_empty());
    assert!(worker.demoted.contains_key(&exited));

    // GameThread is likewise throttled.
    worker.step(Event::GameThread {
        key: 1,
        tid: 1,
        counter: None,
    });
    assert!(worker.demoted.contains_key(&exited));

    // Past DEFAULT_DEMOTE_DELAY (2000 ms) but still below configured 5000 ms.
    worker.expire_at(t0 + Duration::from_millis(2500), true);
    assert!(worker.demoted.contains_key(&exited));

    // Reaching configured demote_delay triggers release_exited().
    worker.expire_at(t0 + Duration::from_millis(5000), true);
    assert!(worker.demoted.is_empty());

    // Non-game events such as GameStop release exited processes immediately.
    worker.demoted.insert(exited, Vec::new());
    worker.last_exit_check = Some(Instant::now());
    worker.step(Event::GameStop(1));
    assert!(worker.demoted.is_empty());

    // Configured demote delay shorter than DEFAULT_DEMOTE_DELAY (50 ms vs 2000 ms).
    let mut short_worker = Worker::new(Config::from_lookup(|key| match key {
        "DENIAL_CPU_HINTS" => Some("0".to_owned()),
        "DENIAL_GPU_HINTS" => Some("0".to_owned()),
        "DENIAL_CPU_HINTS_DEMOTE_MS" => Some("50".to_owned()),
        _ => None,
    }));
    assert_eq!(short_worker.config.demote_delay, Duration::from_millis(50));
    short_worker.expire();
    let t1 = short_worker.last_exit_check.unwrap();
    short_worker.demoted.insert(exited, Vec::new());
    short_worker.expire_at(t1 + Duration::from_millis(49), true);
    assert!(short_worker.demoted.contains_key(&exited));
    short_worker.expire_at(t1 + Duration::from_millis(50), true);
    assert!(short_worker.demoted.is_empty());
}

#[test]
fn configuration_defaults_and_validation() {
    let config = Config::from_lookup(|_| None);
    assert!(config.cpu && config.gpu);
    assert_eq!(config.boost, None);
    assert_eq!(config.focus, DEFAULT_FOCUS_MINIMUM);
    assert_eq!(config.background_max, None);
    assert_eq!(config.hold, DEFAULT_HOLD);
    assert_eq!(config.demote_delay, DEFAULT_DEMOTE_DELAY);
    assert!(config.pin);
    let config = Config::from_lookup(|key| {
        Some(
            match key {
                "DENIAL_GPU_HINTS" => "0",
                "DENIAL_CPU_HINTS_BOOST" => "900",
                "DENIAL_CPU_HINTS_FOCUS" => "2048",
                "DENIAL_CPU_HINTS_BACKGROUND_MAX" => "400",
                "DENIAL_CPU_HINTS_HOLD_MS" => "250",
                "DENIAL_CPU_HINTS_PIN" => "0",
                "DENIAL_CPU_HINTS_THREADS" => " Paint , ,Compositor",
                _ => return None,
            }
            .to_owned(),
        )
    });
    assert!(config.cpu && !config.gpu);
    assert_eq!(config.boost, Some(900));
    assert_eq!(
        config.focus, DEFAULT_FOCUS_MINIMUM,
        "out-of-range value falls back"
    );
    assert_eq!(config.background_max, Some(400));
    assert_eq!(config.hold, Duration::from_millis(250));
    assert!(!config.pin);
    assert_eq!(config.extra_names, ["Paint", "Compositor"]);
}

#[test]
fn floors_and_pinning_follow_the_little_tier() {
    let domain = cpu_affinity::parse_list("0-7").unwrap();
    let little_cpus = cpu_affinity::parse_list("0-5").unwrap();
    let capacities = (0..8)
        .map(|cpu| (cpu, if cpu < 6 { 762 } else { 1024 }))
        .collect::<Vec<_>>();
    let topology = Topology::from_capacities(domain, &capacities, None);
    assert_eq!(topology.little, Some((little_cpus, 762)));
    assert_eq!(topology.big_floor(), 763);
    assert_eq!(topology.pin_mask(), Some(little_cpus));

    // A domain that already excludes the big CPUs has nothing to pin.
    let narrow = Topology::from_capacities(little_cpus, &capacities[..6], None);
    assert!(narrow.little.is_none());
    assert_eq!(narrow.pin_mask(), None);

    let uniform = (0..8).map(|cpu| (cpu, 1024)).collect::<Vec<_>>();
    let topology = Topology::from_capacities(domain, &uniform, None);
    assert!(topology.little.is_none());
    assert_eq!(topology.big_floor(), HOMOGENEOUS_BOOST);
    assert_eq!(topology.pin_mask(), None);

    // An explicit map supplies the tiers when capacities are uniform, but
    // a floor cannot leave a tier the kernel rates at full capacity.
    let groups = Groups::new(
        domain,
        cpu_affinity::parse_list("6-7").unwrap(),
        little_cpus,
    )
    .unwrap();
    let topology = Topology::from_capacities(domain, &uniform, Some(groups));
    assert!(topology.little.is_none());
    let topology = Topology::from_capacities(domain, &capacities, Some(groups));
    assert_eq!(topology.little, Some((little_cpus, 762)));
}

/// A shell running `sleep` as its child, as an application with a job.
struct App {
    shell: std::process::Child,
    root: Process,
    job: Process,
}

impl App {
    fn start() -> Self {
        let shell = std::process::Command::new("sh")
            .args(["-c", "sleep 30 & wait"])
            .spawn()
            .expect("sh starts");
        let pid = shell.id() as libc::pid_t;
        let deadline = Instant::now() + Duration::from_secs(5);
        let job = loop {
            if let Some(&job) = process_children().get(&pid).and_then(|jobs| jobs.first()) {
                break job;
            }
            assert!(Instant::now() < deadline, "the job never started");
            std::thread::sleep(Duration::from_millis(10));
        };
        Self {
            root: Process::identify(pid).unwrap(),
            job: Process::identify(job).unwrap(),
            shell,
        }
    }
}

impl Drop for App {
    fn drop(&mut self) {
        // SAFETY: kill only signals; the job may already be gone.
        unsafe { libc::kill(self.job.pid, libc::SIGKILL) };
        let _ = self.shell.kill();
        let _ = self.shell.wait();
    }
}

/// A worker that pins without capping, with the first CPU of this test's
/// own domain as the little tier. None where only one CPU is allowed.
fn pinning_worker() -> Option<(Worker, CpuSet, CpuSet)> {
    let domain = sched_getaffinity(Pid::from_raw(std::process::id() as i32)).ok()?;
    let first = (0..CpuSet::MAX_CPU).find(|&cpu| domain.is_set(cpu))?;
    let mut little = CpuSet::new();
    little.set(first);
    if domain.count() < 2 {
        return None;
    }
    let mut worker = Worker::new(Config::from_lookup(|key| {
        (key == "DENIAL_CPU_HINTS_BACKGROUND_MAX").then(|| "1024".to_owned())
    }));
    worker.topology = Some(Topology {
        domain,
        little: Some((little, 222)),
    });
    Some((worker, domain, little))
}

fn affinity(process: Process) -> CpuSet {
    sched_getaffinity(Pid::from_raw(process.pid)).unwrap()
}

/// Lets every pending demotion fall due and runs it.
fn demote_pending(worker: &mut Worker) {
    for (_, due) in &mut worker.pending {
        *due = Instant::now();
    }
    worker.expire();
}

#[test]
fn a_game_its_launcher_started_keeps_the_domain_while_in_front() {
    let Some((mut worker, domain, little)) = pinning_worker() else {
        return;
    };
    let launcher = App::start();
    worker.focus(Some(launcher.root.pid));
    // The game's window takes focus; the launcher leaves it.
    worker.focus(Some(launcher.job.pid));
    demote_pending(&mut worker);
    assert_eq!(affinity(launcher.root), little);
    assert_eq!(affinity(launcher.job), domain);

    // Back to the launcher: it gets the whole domain again.
    worker.focus(Some(launcher.root.pid));
    assert_eq!(affinity(launcher.root), domain);
}

#[test]
fn focusing_a_process_of_a_demoted_application_restores_it() {
    let Some((mut worker, domain, little)) = pinning_worker() else {
        return;
    };
    let launcher = App::start();
    worker.focus(Some(launcher.root.pid));
    worker.focus(None);
    demote_pending(&mut worker);
    assert_eq!(affinity(launcher.root), little);
    assert_eq!(affinity(launcher.job), little);

    worker.focus(Some(launcher.job.pid));
    assert_eq!(affinity(launcher.job), domain);
    assert_eq!(affinity(launcher.root), little);
    // The launcher no longer answers for the job it handed over.
    assert!(
        worker.demoted[&launcher.root]
            .iter()
            .all(|member| *member != launcher.job)
    );
}

#[test]
fn a_job_left_behind_by_an_exited_application_gets_the_domain_back() {
    let Some((mut worker, domain, little)) = pinning_worker() else {
        return;
    };
    let mut terminal = App::start();
    worker.focus(Some(terminal.root.pid));
    worker.focus(None);
    demote_pending(&mut worker);
    assert_eq!(affinity(terminal.job), little);

    // The terminal exits; its job runs on without a parent in the tree.
    terminal.shell.kill().unwrap();
    terminal.shell.wait().unwrap();
    worker.expire();
    assert!(worker.demoted.is_empty());
    assert_eq!(affinity(terminal.job), domain);
}

#[test]
fn clamps_another_thread_without_changing_its_policy() {
    use std::sync::mpsc::channel;
    let (tid_sender, tid_receiver) = channel();
    let (spawn_sender, spawn_receiver) = channel::<bool>();
    let (child_sender, child_receiver) = channel();
    let worker = std::thread::spawn(move || {
        // SAFETY: gettid has no arguments.
        let tid = unsafe { libc::syscall(libc::SYS_gettid) } as libc::pid_t;
        tid_sender.send(tid).unwrap();
        while spawn_receiver.recv().unwrap() {
            let child = std::thread::spawn(|| get_attr(0).unwrap().sched_util_min);
            child_sender.send(child.join().unwrap()).unwrap();
        }
    });
    let finish = || {
        spawn_sender.send(false).unwrap();
    };
    let tid = tid_receiver.recv().unwrap();
    let before = get_attr(tid).unwrap();
    match set_clamp(tid, Some(600), None, true) {
        Ok(()) => {}
        // Nix's build sandbox blocks scheduling-attribute syscalls.
        Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
            finish();
            worker.join().unwrap();
            return;
        }
        Err(error) => panic!("kernel must accept a utilization floor: {error}"),
    }
    let after = get_attr(tid).unwrap();
    assert_eq!(after.sched_util_min, 600);
    assert_eq!(after.sched_policy, before.sched_policy);
    assert_eq!(after.sched_nice, before.sched_nice);
    let reset_on_fork = libc::SCHED_FLAG_RESET_ON_FORK as u64;
    if before.sched_policy == libc::SCHED_OTHER as u32 {
        assert_ne!(after.sched_flags & reset_on_fork, 0);
        // A thread created by the floored thread starts without the floor.
        spawn_sender.send(true).unwrap();
        assert_eq!(child_receiver.recv().unwrap(), 0);
    } else {
        // Tests can inherit another policy, such as the SCHED_IDLE of a
        // build host's Nix daemon. set_clamp keeps that policy and so its
        // reset-on-fork state.
        assert_eq!(
            after.sched_flags & reset_on_fork,
            before.sched_flags & reset_on_fork
        );
    }

    set_clamp(tid, Some(0), Some(500), false).unwrap();
    let capped = get_attr(tid).unwrap();
    assert_eq!((capped.sched_util_min, capped.sched_util_max), (0, 500));
    assert_eq!(capped.sched_policy, before.sched_policy);
    set_clamp(tid, None, Some(UTIL_MAX), false).unwrap();
    let restored = get_attr(tid).unwrap();
    assert_eq!(restored.sched_util_max, UTIL_MAX);
    set_clamp_with_attr(tid, &restored, Some(400), None, true).unwrap();
    let reused = get_attr(tid).unwrap();
    assert_eq!(reused.sched_util_min, 400);
    assert_eq!(reused.sched_policy, before.sched_policy);
    finish();
    worker.join().unwrap();
}
