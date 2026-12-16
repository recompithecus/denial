part of 'shell_osk_panel.dart';

/// Three suggestions, the one a space commits in the middle, and at the
/// right end the key that shows and hides the shortcut row, lit while it
/// shows; none where [shortcuts] is null.
class _SuggestionStrip extends StatelessWidget {
  const _SuggestionStrip({
    required this.words,
    required this.autoCommit,
    required this.onSelected,
    required this.shortcuts,
    required this.onShortcuts,
    this.refined = false,
  });

  final List<String> words;
  final bool autoCommit;
  final ValueChanged<String>? onSelected;
  final bool? shortcuts;
  final VoidCallback onShortcuts;

  /// The sheet's look: smaller words, and a divider only between two.
  final bool refined;

  static const double _toggleWidth = 56;

  @override
  Widget build(BuildContext context) {
    String? at(int index) => index < words.length ? words[index] : null;
    final slots = [at(1), at(0), at(2)];
    Widget divider(bool shown) => refined
        ? Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: 1,
              height: 20,
              child: shown
                  ? ColoredBox(color: context.shellColors.hairlineSoft)
                  : null,
            ),
          )
        : SizedBox(
            width: 1,
            height: 26,
            child: ColoredBox(color: context.shellColors.hairline),
          );
    final shortcuts = this.shortcuts;
    return Row(
      children: [
        // The middle suggestion stays over the space bar.
        if (shortcuts != null) const SizedBox(width: _toggleWidth),
        for (var index = 0; index < slots.length; index++) ...[
          if (index > 0)
            divider(slots[index] != null && slots[index - 1] != null),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: slots[index] == null || onSelected == null
                  ? null
                  : () => onSelected!(slots[index]!),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(6, refined ? 6 : 0, 6, 0),
                  child: Text(
                    slots[index] ?? '',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: ShellText.cardTitle.copyWith(
                      color: context.shellColors.panelText,
                      // The letter keys' label size, or smaller than
                      // the refined letters.
                      fontSize: refined ? 19 : 25,
                      fontWeight: index == 1 && autoCommit
                          ? (refined ? FontWeight.w500 : FontWeight.w600)
                          : FontWeight.w400,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (shortcuts != null)
          _ShortcutsToggle(
            width: _toggleWidth,
            shown: shortcuts,
            onTap: onShortcuts,
            refined: refined,
          ),
      ],
    );
  }
}

/// An input method's candidates after the text they come from, scrolled
/// sideways, with arrows for its pages. A candidate types when tapped.
class _CandidateStrip extends StatelessWidget {
  const _CandidateStrip({
    required this.panel,
    required this.onSelected,
    required this.onPage,
    required this.shortcuts,
    required this.onShortcuts,
    this.refined = false,
  });

  final DenialInputMethodPanel panel;
  final ValueChanged<int> onSelected;
  final ValueChanged<bool> onPage;
  final bool? shortcuts;
  final VoidCallback onShortcuts;
  final bool refined;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final candidates = panel.candidates;
    final shortcuts = this.shortcuts;
    Widget arrow(IconData icon, bool forward) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onPage(forward),
      child: SizedBox(
        width: 44,
        child: Icon(icon, size: 26, color: colors.textSecondary),
      ),
    );
    return Row(
      children: [
        if (panel.preedit.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                panel.preedit,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: ShellText.cardTitle.copyWith(
                  color: colors.textSecondary,
                  fontSize: 16,
                  height: 1,
                ),
              ),
            ),
          ),
        if (panel.previous) arrow(Icons.keyboard_arrow_left_rounded, false),
        Expanded(
          child: ListView.builder(
            // A new word starts at its first candidate.
            key: ValueKey(panel.preedit),
            scrollDirection: Axis.horizontal,
            itemCount: candidates.length,
            itemBuilder: (context, index) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  child: Text(
                    candidates[index],
                    maxLines: 1,
                    softWrap: false,
                    style: ShellText.cardTitle.copyWith(
                      color: colors.panelText,
                      fontSize: 22,
                      fontWeight: index == panel.cursor
                          ? FontWeight.w600
                          : FontWeight.w400,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (panel.next) arrow(Icons.keyboard_arrow_right_rounded, true),
        if (shortcuts != null)
          _ShortcutsToggle(
            width: _SuggestionStrip._toggleWidth,
            shown: shortcuts,
            onTap: onShortcuts,
            refined: refined,
          ),
      ],
    );
  }
}

class _ShortcutsToggle extends StatelessWidget {
  const _ShortcutsToggle({
    required this.width,
    required this.shown,
    required this.onTap,
    this.refined = false,
  });

  final double width;
  final bool shown;
  final VoidCallback onTap;

  /// Lit by a light veil, not the accent.
  final bool refined;

  @override
  Widget build(BuildContext context) {
    final accent = context.shellTheme.accentPalette;
    return Semantics(
      button: true,
      toggled: shown,
      label: context.l10n.oskShortcutKeys,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Center(
            child: refined ? _refined(context) : _classic(context, accent),
          ),
        ),
      ),
    );
  }

  Widget _classic(BuildContext context, ShellAccentPalette accent) => Container(
    width: 44,
    height: 40,
    decoration: BoxDecoration(
      color: shown ? accent.container : null,
      borderRadius: context.shellTheme.borderRadius(12),
    ),
    child: Icon(
      Icons.terminal_rounded,
      size: 24,
      color: shown ? accent.onContainer : context.shellColors.textSecondary,
    ),
  );

  Widget _refined(BuildContext context) {
    final colors = context.shellColors;
    return Container(
      width: 40,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: shown ? colors.panelText.withValues(alpha: 0.12) : null,
        borderRadius: context.shellTheme.borderRadius(8),
      ),
      child: _Glyph(
        _GlyphShape.terminal,
        size: _RefinedLook.iconSize,
        color: shown ? colors.panelText : colors.textSecondary,
      ),
    );
  }
}
