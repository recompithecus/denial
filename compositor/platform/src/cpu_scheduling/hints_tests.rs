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
    assert_eq!(get_attr(tid).unwrap().sched_util_max, UTIL_MAX);
    finish();
    worker.join().unwrap();
}
