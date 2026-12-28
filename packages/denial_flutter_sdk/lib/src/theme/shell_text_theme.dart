import 'package:flutter/widgets.dart';

import 'shell_color_scheme.dart';
import 'shell_type_scale.dart';

@immutable
class ShellTextTheme {
  const ShellTextTheme({
    required this.base,
    required this.statusClock,
    required this.systemBarValue,
    required this.systemBarCaption,
    required this.shadeClock,
    required this.shadeDate,
    required this.lockClock,
    required this.lockDate,
    required this.lockStatus,
    required this.lockChip,
    required this.cardTitle,
  });

  factory ShellTextTheme.from(
    ShellColorScheme colors, {
    String fontFamily = '',
    ShellTextRoles roles = ShellTextRoles.denial,
  }) {
    TextStyle resolve(TextStyle style, Color color) {
      return style.copyWith(
        color: color,
        fontFamily: fontFamily.isEmpty ? style.fontFamily : fontFamily,
      );
    }

    return ShellTextTheme(
      base: resolve(roles.base, colors.textPrimary),
      statusClock: resolve(roles.statusClock, colors.textPrimary),
      systemBarValue: resolve(roles.systemBarValue, colors.textPrimary),
      systemBarCaption: resolve(roles.systemBarCaption, colors.textSecondary),
      shadeClock: resolve(roles.shadeClock, colors.panelText),
      shadeDate: resolve(roles.shadeDate, colors.textSecondary),
      lockClock: resolve(roles.lockClock, colors.textPrimary),
      lockDate: resolve(roles.lockDate, colors.textSecondary),
      lockStatus: resolve(roles.lockStatus, colors.textSecondary),
      lockChip: resolve(roles.lockChip, colors.textPrimary),
      cardTitle: resolve(roles.cardTitle, colors.textPrimary),
    );
  }

  final TextStyle base;
  final TextStyle statusClock;
  final TextStyle systemBarValue;
  final TextStyle systemBarCaption;
  final TextStyle shadeClock;
  final TextStyle shadeDate;
  final TextStyle lockClock;
  final TextStyle lockDate;
  final TextStyle lockStatus;
  final TextStyle lockChip;
  final TextStyle cardTitle;

  static ShellTextTheme lerp(
    ShellTextTheme first,
    ShellTextTheme second,
    double t,
  ) {
    TextStyle blend(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return ShellTextTheme(
      base: blend(first.base, second.base),
      statusClock: blend(first.statusClock, second.statusClock),
      systemBarValue: blend(first.systemBarValue, second.systemBarValue),
      systemBarCaption: blend(first.systemBarCaption, second.systemBarCaption),
      shadeClock: blend(first.shadeClock, second.shadeClock),
      shadeDate: blend(first.shadeDate, second.shadeDate),
      lockClock: blend(first.lockClock, second.lockClock),
      lockDate: blend(first.lockDate, second.lockDate),
      lockStatus: blend(first.lockStatus, second.lockStatus),
      lockChip: blend(first.lockChip, second.lockChip),
      cardTitle: blend(first.cardTitle, second.cardTitle),
    );
  }
}
