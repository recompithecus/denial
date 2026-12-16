part of 'shell_osk_panel.dart';

/// The rows the keys follow.
extension _OskLayout on _ShellOskPanelState {
  OskLetterLayout get _layout {
    final method = _inputMethod;
    if (method != null) return oskLetterLayout(method.layout, method.variant);
    return widget.layout ?? _usLayout;
  }

  List<OskRowData> get _letterRows {
    final key = (_layout, _onNextLayout != null);
    if (_lettersFor != key) {
      _lettersFor = key;
      _letters = oskLetterRows(_layout, languageKey: key.$2);
    }
    return _letters;
  }

  List<OskRowData> get _rows => switch (_layer) {
    OskLayer.letters => _letterRows,
    OskLayer.numbers => OskRows.numbers,
    OskLayer.symbols => OskRows.extraSymbols,
  };

  void _toggleShortcuts() {
    widget.onKeyDown?.call();
    widget.onShortcutsChanged?.call(!widget.shortcuts);
  }

  /// Places the keys of the current layer in [size], under a strip when
  /// [strip]: the sheet's rows, the deck's top row and wings, or the
  /// shortcut keys at a landscape sheet's sides.
  OskGeometry _layoutKeys(
    BoxConstraints constraints,
    Size size, {
    required bool deck,
    required bool strip,
    required bool atSides,
    required bool shortcutRow,
  }) {
    final rows = _rows;
    final safeBottom = deck ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final compact = constraints.maxWidth < 560 || constraints.maxHeight < 390;
    final horizontalPadding = deck ? 10.0 : (compact ? 8.0 : 12.0);
    final padding = deck
        ? const EdgeInsets.all(10.0)
        : EdgeInsets.fromLTRB(
            horizontalPadding,
            strip ? 2.0 : (compact ? 10.0 : 14.0),
            horizontalPadding,
            math.max(safeBottom + 6, compact ? 22.0 : 26.0),
          );
    final keyGap = compact ? 5.0 : 6.0;
    final rowGap = compact ? 6.0 : 7.0;
    final deckSides = deck && size.width >= 640;
    final double rowHeight;
    final double topRowHeight;
    final OskRowData? topRow;
    if (deck) {
      final units =
          rows.length + (rows.length - 1) * (oskTallRow - 1) + _deckTopRow;
      rowHeight =
          ((size.height - padding.vertical - rowGap * rows.length) / units)
              .clamp(0.0, 148.0)
              .toDouble();
      topRowHeight = rowHeight * _deckTopRow;
      topRow = deckSides
          ? (_layer == OskLayer.letters
                ? OskRows.deckNumbers
                : OskRows.deckFunctions)
          : OskRows.deckCompactShortcuts;
    } else {
      final maxRowHeight = rows.length <= 4
          ? (compact ? 78.0 : 88.0)
          : (compact ? 70.0 : 76.0);
      // The panel grew by the shortcut row; the other rows keep their size.
      final shortcutSpace = shortcutRow
          ? ReferenceShellMetrics.oskShortcutRowExtent
          : 0.0;
      // Rows always fit the panel, however short a landscape view makes it.
      rowHeight =
          ((size.height -
                      padding.vertical -
                      shortcutSpace -
                      rowGap * (rows.length - 1)) /
                  (rows.length + (rows.length - 1) * (oskTallRow - 1)))
              .clamp(0.0, maxRowHeight)
              .toDouble();
      topRow = shortcutRow ? OskRows.shortcuts : null;
      topRowHeight = shortcutSpace - rowGap;
    }
    final ({double keys, double side})? sides;
    if (deckSides) {
      final inner = size.width - padding.horizontal;
      final wingGap = (keyGap * 2.5).clamp(10.0, 18.0);
      final usable = math.max(0.0, inner - wingGap * 2);
      final keysWidth = usable * (10.0 / 15.2);
      final blockWidth = math.max(0.0, (usable - keysWidth) / 2);
      sides = (
        keys: keysWidth,
        side: math.max(0.0, (blockWidth - keyGap * 2) / 3),
      );
    } else if (atSides) {
      sides = (
        keys: math.min(
          MediaQuery.sizeOf(context).shortestSide,
          size.width * 0.6,
        ),
        side: (rowHeight * 1.1).clamp(44.0, 76.0).toDouble(),
      );
    } else {
      sides = null;
    }
    return OskGeometry.layout(
      rows,
      size: size,
      padding: padding,
      keyGap: keyGap,
      rowGap: rowGap,
      rowHeight: rowHeight,
      topRow: topRow,
      topRowHeight: topRowHeight,
      sides: sides,
      deckSides: deckSides,
    );
  }

  /// The keys, the swipe trail over them, and the bubble over the held key.
  Widget _keysLayer(OskGeometry geometry, Size size, {required bool deck}) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _recognizer.addPointer,
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: _pressed,
                  builder: (context, _) => Stack(
                    children: [
                      for (final key in geometry.keys)
                        Positioned.fromRect(
                          rect: key.rect,
                          child: _OskKeyCap(
                            spec: key.spec,
                            deck: deck,
                            keyHeight: key.rect.height,
                            spaceLabel: _onNextLayout == null
                                ? null
                                : _layoutName,
                            shift: _shift,
                            ctrlArmed: _ctrlArmed,
                            altArmed: _altArmed,
                            superHeld: _superHeld,
                            ctrlOnSymbols: _ctrlOnSymbols,
                            enterAction: _enterAction,
                            pressed: _pressed.contains(key.spec),
                            onActivate: () => _commit(key.spec),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: _SwipeTrailLayer(
                    trail: _trail,
                    color: context.shellTheme.accentPalette.primary,
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<_Bubble?>(
              valueListenable: _popup,
              builder: (context, bubble, _) => bubble == null
                  ? const Positioned(left: 0, top: 0, child: SizedBox())
                  : _KeyPopup(
                      bubble: bubble,
                      capital: _shift != OskShift.off,
                      width: size.width,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// The suggestions, or an input method's candidates, [height] tall, with
  /// the shortcut row's key unless [shortcuts] is null. A vertical drag on
  /// it moves the sheet.
  Widget _stripLayer(
    ValueListenable<_StripSuggestions> suggestions,
    double height, {
    required bool? shortcuts,
    required bool deck,
  }) {
    Widget strip = SizedBox(
      height: height,
      child: ValueListenableBuilder<DenialInputMethodPanel>(
        valueListenable: _candidates,
        builder: (context, candidates, _) => candidates.composing
            ? _CandidateStrip(
                panel: candidates,
                onSelected: (index) {
                  widget.onKeyDown?.call();
                  widget.onCandidate?.call(index);
                },
                onPage: (forward) {
                  widget.onKeyDown?.call();
                  widget.onCandidatePage?.call(forward);
                },
                shortcuts: shortcuts,
                onShortcuts: _toggleShortcuts,
              )
            : ValueListenableBuilder<_StripSuggestions>(
                valueListenable: suggestions,
                builder: (context, stripState, _) => _SuggestionStrip(
                  words: stripState.words,
                  autoCommit: stripState.autoCommit,
                  onSelected: _pickSuggestion,
                  shortcuts: shortcuts,
                  onShortcuts: _toggleShortcuts,
                ),
              ),
      ),
    );
    if (deck) {
      strip = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: context.shellColors.hairlineSoft),
          ),
        ),
        child: strip,
      );
    }
    if (widget.onStripDragStart != null ||
        widget.onStripDragUpdate != null ||
        widget.onStripDragEnd != null) {
      strip = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => widget.onStripDragStart?.call(),
        onVerticalDragUpdate: (details) =>
            widget.onStripDragUpdate?.call(details.delta.dy),
        onVerticalDragEnd: (details) =>
            widget.onStripDragEnd?.call(details.primaryVelocity ?? 0.0),
        onVerticalDragCancel: () => widget.onStripDragCancel?.call(),
        child: strip,
      );
    }
    return strip;
  }
}
