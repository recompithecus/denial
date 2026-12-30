/// Times and dates as this plugin writes them.
library;

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

DateTime _toLocal(DateTime at) => at.toLocal();

final class QuotaWords {
  const QuotaWords({this.clock24 = false, this._local = _toLocal});

  /// 13:40 rather than 1:40 PM.
  final bool clock24;

  /// The reader's own time zone.
  final DateTime Function(DateTime at) _local;

  /// To the nearest minute: the services name 13:59:59 for 14:00.
  DateTime _minute(DateTime at) => _local(
    DateTime.fromMillisecondsSinceEpoch(
      (at.millisecondsSinceEpoch / Duration.millisecondsPerMinute).round() *
          Duration.millisecondsPerMinute,
      isUtc: true,
    ),
  );

  /// `1:40 AM`, or `01:40`.
  String time(DateTime at) {
    final local = _minute(at);
    final minute = local.minute.toString().padLeft(2, '0');
    if (clock24) return '${local.hour.toString().padLeft(2, '0')}:$minute';
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
  }

  /// `Sat`.
  String weekday(DateTime at) => _weekdays[_minute(at).weekday - 1];

  /// `Oct 22`.
  String date(DateTime at) {
    final local = _minute(at);
    return '${_months[local.month - 1]} ${local.day}';
  }

  /// The day a thing ends: a time today, a weekday within the week, a date
  /// after that.
  String day(DateTime at, DateTime now) => switch (_daysAhead(at, now)) {
    <= 0 => time(at),
    < 7 => weekday(at),
    _ => date(at),
  };

  /// The same with the time: `Sat 8:00 AM`, `Oct 22, 8:00 AM`. A week ahead
  /// still reads as its weekday.
  String moment(DateTime at, DateTime now) => switch (_daysAhead(at, now)) {
    <= 0 => time(at),
    <= 7 => '${weekday(at)} ${time(at)}',
    _ => '${date(at)}, ${time(at)}',
  };

  int _daysAhead(DateTime at, DateTime now) {
    final day = _minute(at);
    final today = _local(now);
    return DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }
}

/// `33 hours`, `6 days`: a span in a sentence.
String span(Duration left) {
  final hours = (left.inMilliseconds / Duration.millisecondsPerHour).round();
  if (hours < 48) return hours <= 1 ? '1 hour' : '$hours hours';
  return '${(hours / 24).round()} days';
}

/// `3 min ago`: how old a reading is.
String age(Duration old) {
  if (old.inMinutes < 1) return 'just now';
  if (old.inMinutes < 60) return '${old.inMinutes} min ago';
  if (old.inHours < 24) return '${old.inHours} h ago';
  return '${old.inDays} d ago';
}
