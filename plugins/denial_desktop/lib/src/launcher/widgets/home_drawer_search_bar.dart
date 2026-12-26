import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import 'home_drawer_metrics.dart';

/// The app drawer's search field: a pill of the shell's glass, live like the
/// keyboard's, so the apps that scroll under it show through frosted. Its
/// sizes and text are the theme's ([HomeDrawerMetrics]).
///
/// While the drawer shows photos like one photo, that photo stands in the
/// field as [likeThis], and the clear button leaves it.
class HomeDrawerSearchBar extends StatelessWidget {
  const HomeDrawerSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    this.placeholder,
    this.likeThis,
    this.onLeaveLikeThis,
  });

  static const double maxWidth = 560;

  final TextEditingController controller;
  final FocusNode focusNode;

  /// The keyboard's search key.
  final VoidCallback onSubmit;

  /// The words before anything is typed; upstream's when null.
  final String? placeholder;

  /// The photo More like this searches from, as a small picture.
  final Widget? likeThis;
  final VoidCallback? onLeaveLikeThis;

  static final _inputFormatters = <TextInputFormatter>[
    FilteringTextInputFormatter.deny(RegExp(r'[\u0000-\u001F\u007F]')),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final metrics = HomeDrawerMetrics.of(context);
    final height = metrics.fieldHeight;
    final radius = theme.borderRadius(height / 2);
    final frosted =
        theme.effectivePanelOpacity < 1 &&
        theme.backdropBlurEnabled &&
        (theme.transparencyMode == ShellTransparencyMode.glass ||
            theme.backdropBlurSigma > 0);
    // Dark in a light theme too, as the drawer is: its text is white. With
    // nothing to frost the apps beneath, it hides them instead.
    final backing = theme.opaque
        ? HomeDrawerMetrics.colorsOf(context).surfaceContainerHighest
              .withValues(alpha: 1)
        : frosted
        ? ShellMediaColors.darkSurface.withValues(
            alpha: theme.effectivePanelOpacity,
          )
        : ShellMediaColors.glassSurfaceStrong;
    // Light on a dark field, and still read where a theme's is not dark.
    Color inkOf(Color light) =>
        theme.opaque ? theme.inkOn(light, [backing]) : light;
    final ink = inkOf(ShellMediaColors.lightForeground);
    final secondInk = inkOf(ShellMediaColors.lightForegroundSecondary);
    final l10n = context.l10n;
    final hint = placeholder ?? l10n.desktopSearchApplications;
    final like = likeThis;
    final style = ShellText.base.merge(metrics.fieldText).copyWith(color: ink);
    return Semantics(
      textField: true,
      label: hint,
      child: GestureDetector(
        // The whole pill takes the tap, not only the line of text.
        behavior: HitTestBehavior.opaque,
        onTap: focusNode.requestFocus,
        child: SizedBox(
          height: height,
          child: ShellBackdropBlur(
            separateChild: true,
            blur: frosted,
            borderRadius: radius,
            child: ListenableBuilder(
              listenable: Listenable.merge([controller, focusNode]),
              builder: (context, field) {
                final hasQuery = controller.text.isNotEmpty;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: backing,
                    borderRadius: radius,
                    border: theme.flowBorder(
                      focused: focusNode.hasFocus,
                      own: ShellMediaColors.lightOutline,
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(width: metrics.fieldInset),
                      ShellIcon(
                        Icons.search_rounded,
                        size: metrics.glyph,
                        color: secondInk,
                      ),
                      SizedBox(width: metrics.glyphGap),
                      Expanded(
                        child: Stack(
                          alignment: AlignmentDirectional.centerStart,
                          children: [
                            if (!hasQuery && like != null)
                              IgnorePointer(
                                child: Row(
                                  children: [
                                    like,
                                    SizedBox(width: metrics.labelGap),
                                    Flexible(
                                      child: Text(
                                        l10n.homeDrawerLikeThisPhoto,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (!hasQuery)
                              IgnorePointer(
                                child: ExcludeSemantics(
                                  child: Text(
                                    hint,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: style.copyWith(
                                      color: secondInk,
                                      fontWeight: metrics.placeholderWeight,
                                    ),
                                  ),
                                ),
                              ),
                            field!,
                          ],
                        ),
                      ),
                      if (hasQuery || (like != null && onLeaveLikeThis != null))
                        Semantics(
                          button: true,
                          label: hasQuery
                              ? l10n.desktopClearApplicationSearch
                              : l10n.homeDrawerLeaveLikeThis,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: hasQuery
                                ? controller.clear
                                : onLeaveLikeThis,
                            child: SizedBox.square(
                              dimension: metrics.clearTarget,
                              child: ShellIcon(
                                Icons.close_rounded,
                                size: metrics.glyph,
                                color: secondInk,
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(width: metrics.fieldInset),
                    ],
                  ),
                );
              },
              child: KeyboardOnTap(
                focusNode: focusNode,
                child: EditableText(
                  controller: controller,
                  focusNode: focusNode,
                  mouseCursor: ShellMouseCursors.text,
                  maxLines: 1,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.search,
                  // The search key opens an app; it does not end the search.
                  onEditingComplete: () {},
                  onSubmitted: (_) => onSubmit(),
                  style: style,
                  cursorColor: theme.caret,
                  backgroundCursorColor: secondInk,
                  selectionColor: theme.selectionOn(
                    theme.accentPalette.selection,
                    ink: theme.colors.textPrimary,
                    field: theme.colors.surfaceContainerHigh,
                  ),
                  inputFormatters: _inputFormatters,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
