/// A recording process and the file it writes, as the state file names
/// them.
class RunningRecording {
  const RunningRecording({required this.pid, required this.path});

  final int pid;
  final String path;
}

/// What the shell knows of the recorder between two looks at its files.
/// Pure: the controller reads the files and feeds what it found in here.
class ScreenRecordingFollow {
  const ScreenRecordingFollow({this.running, this.launchedFile});

  /// The recording that ran at the last look.
  final RunningRecording? running;

  /// The file of a recording the shell has started and not yet seen end.
  final String? launchedFile;

  /// The shell started a recording into [file].
  ScreenRecordingFollow launched(String file) =>
      ScreenRecordingFollow(running: running, launchedFile: file);

  /// The next look: [running] is the live recording the state file names,
  /// [exited] whether the wrapper's exit file is there, and [patienceOver]
  /// whether the recorder has had its time to answer.
  ScreenRecordingStep next({
    required RunningRecording? running,
    required bool exited,
    required bool patienceOver,
  }) {
    if (running != null) {
      return ScreenRecordingStep(
        ScreenRecordingFollow(running: running, launchedFile: launchedFile),
      );
    }
    final was = this.running;
    if (was != null) {
      return ScreenRecordingStep(
        const ScreenRecordingFollow(),
        ended: was.path,
      );
    }
    final launched = launchedFile;
    if (launched == null) {
      return const ScreenRecordingStep(ScreenRecordingFollow());
    }
    // It ended before the shell saw it run; its file says how.
    if (exited) {
      return ScreenRecordingStep(
        const ScreenRecordingFollow(),
        ended: launched,
      );
    }
    if (patienceOver) {
      return const ScreenRecordingStep(ScreenRecordingFollow(), failed: true);
    }
    return ScreenRecordingStep(this, waiting: true);
  }
}

/// Where one look leaves the shell.
class ScreenRecordingStep {
  const ScreenRecordingStep(
    this.follow, {
    this.ended,
    this.failed = false,
    this.waiting = false,
  });

  final ScreenRecordingFollow follow;

  /// The file of a recording that has just ended; it may hold no video.
  final String? ended;

  /// The recorder the shell started never ran.
  final bool failed;

  /// The recorder the shell started has not shown yet; keep waiting.
  final bool waiting;
}
