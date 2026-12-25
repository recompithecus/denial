import 'package:flutter/widgets.dart';

import '../theme/shell_top_bar_look.dart';

/// One row of a menu the system bar opens: something before its words, the
/// words, and a value at its end. Lit under the pointer when it [acts].
class ShellTopBarMenuRow extends StatefulWidget {
  const ShellTopBarMenuRow({
    required this.title,
    this.leading,
    this.trailing,
    this.acts = false,
    super.key,
  });

  final Widget? leading;
  final String title;
  final Widget? trailing;
  final bool acts;

  @override
  State<ShellTopBarMenuRow> createState() => _ShellTopBarMenuRowState();
}

class _ShellTopBarMenuRowState extends State<ShellTopBarMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final look = ShellTopBarLook.of(context);
    final bar = look.bar;
    return MouseRegion(
      opaque: false,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        height: bar.menuRow,
        padding: EdgeInsets.symmetric(horizontal: bar.itemInset),
        decoration: BoxDecoration(
          color: widget.acts && _hovered ? look.lit : null,
          borderRadius: BorderRadius.all(look.itemCorner),
        ),
        child: Row(
          children: [
            if (widget.leading case final leading?) ...[
              leading,
              SizedBox(width: bar.itemInset),
            ],
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: look.words.copyWith(
                  color: look.theme.colors.textPrimary,
                ),
              ),
            ),
            if (widget.trailing case final trailing?) ...[
              SizedBox(width: bar.itemInset),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}
