/// A recording's time as the pill and the card write it: `0:07`, `12:40`,
/// then `1:02:03`. Whole seconds, never negative.
String recordingTimeLabel(Duration time) {
  final seconds = time.isNegative ? 0 : time.inSeconds;
  String two(int value) => value.toString().padLeft(2, '0');
  final hours = seconds ~/ 3600;
  final minutes = seconds ~/ 60 % 60;
  final rest = two(seconds % 60);
  return hours > 0 ? '$hours:${two(minutes)}:$rest' : '$minutes:$rest';
}
