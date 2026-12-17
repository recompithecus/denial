part of 'shell_osk_panel.dart';

/// The rows the keys follow, and where they go.
extension _OskLayout on _ShellOskPanelState {
  OskLetterLayout get _layout {
    final method = _inputMethod;
    if (method != null) return oskLetterLayout(method.layout, method.variant);
    return widget.layout ?? _usLayout;
  }

  /// The letters, with the language key in their bottom row when
  /// [languageKey].
  List<OskRowData> _letterRows({required bool languageKey}) {
    final key = (_layout, languageKey);
    if (_lettersFor != key) {
      _lettersFor = key;
      _letters = oskLetterRows(_layout, languageKey: key.$2);
    }
    return _letters;
  }

  /// The current layer's rows; the language key stays out of the letters'
  /// bottom row while [languageElsewhere].
  List<OskRowData> _rows({bool languageElsewhere = false}) => switch (_layer) {
    OskLayer.letters => _letterRows(
      languageKey: _onNextLayout != null && !languageElsewhere,
    ),
    OskLayer.numbers => OskRows.numbers,
    OskLayer.symbols => OskRows.extraSymbols,
  };

  void _toggleShortcuts() {
    widget.onKeyDown?.call();
    widget.onShortcutsChanged?.call(!widget.shortcuts);
  }

  /// The preset's items this panel can show: the language key only where
  /// there is a next layout.
  List<OskClusterItem> get _clusterItems => [
    for (final item in oskClusterItems(widget.clusterPreset))
      if (item != OskClusterItem.language || _onNextLayout != null) item,
  ];

  /// The sheet's plan for a panel of [panel] size, in [family], under a
  /// strip [strip] tall.
  OskPlan _plan(Size panel, OskFamily family, double strip) => oskPlan(
    panel,
    items: _clusterItems,
    anchors: oskClusterAnchors(widget.clusterPreset),
    strip: strip,
    shortcuts: widget.shortcuts,
    safeBottom: MediaQuery.paddingOf(context).bottom,
    family: family,
  );

  /// Places the sheet's keys in [size] by [plan]: full width, with the
  /// shortcut row above while it shows, or split, with the cluster between
  /// the halves and the keys that did not fit in the shortcut row.
  OskGeometry _layoutSheet(OskPlan plan, Size size) {
    final cluster = plan.cluster;
    final languageInCluster =
        cluster?.cells.any((cell) => cell.item == OskClusterItem.language) ??
        false;
    final rows = _rows(languageElsewhere: languageInCluster);
    if (plan.split) {
      return oskSplitLayout(
        rows,
        plan: plan,
        size: size,
        topRow: OskRowData([
          // The bottom row already has the language key.
          for (final item in plan.rowItems)
            if (item != OskClusterItem.language) ...item.rowKeys,
        ]),
      );
    }
    return OskGeometry.layout(
      rows,
      size: size,
      padding: plan.padding,
      keyGap: plan.keyGap,
      rowGap: plan.rowGap,
      rowHeight: plan.rowHeight,
      topRow: plan.shortcutRow ? OskRows.shortcuts : null,
      topRowHeight: oskShortcutRowSpace - plan.rowGap,
    );
  }

  /// Places the deck's keys in [size], under a strip when [strip]: its
  /// rows, its top row and, when wide, its wings.
  OskGeometry _layoutDeck(
    BoxConstraints constraints,
    Size size, {
    required bool strip,
  }) {
    final rows = _rows();
    final compact = constraints.maxWidth < 560 || constraints.maxHeight < 390;
    const padding = EdgeInsets.all(10.0);
    final keyGap = compact ? 5.0 : 6.0;
    final rowGap = compact ? 6.0 : 7.0;
    final sides = size.width >= 640;
    final units =
        rows.length + (rows.length - 1) * (oskTallRow - 1) + _deckTopRow;
    final rowHeight =
        ((size.height - padding.vertical - rowGap * rows.length) / units)
            .clamp(0.0, 148.0)
            .toDouble();
    final double? side;
    final double keysWidth;
    if (sides) {
      final inner = size.width - padding.horizontal;
      final wingGap = (keyGap * 2.5).clamp(10.0, 18.0);
      final usable = math.max(0.0, inner - wingGap * 2);
      keysWidth = usable * (10.0 / 15.2);
      final blockWidth = math.max(0.0, (usable - keysWidth) / 2);
      side = math.max(0.0, (blockWidth - keyGap * 2) / 3);
    } else {
      side = null;
      keysWidth = 0;
    }
    return OskGeometry.layout(
      rows,
      size: size,
      padding: padding,
      keyGap: keyGap,
      rowGap: rowGap,
      rowHeight: rowHeight,
      topRow: sides
          ? (_layer == OskLayer.letters
                ? OskRows.deckNumbers
                : OskRows.deckFunctions)
          : OskRows.deckCompactShortcuts,
      topRowHeight: rowHeight * _deckTopRow,
      sides: side == null ? null : (keys: keysWidth, side: side),
      deckSides: sides,
    );
  }

  /// The keys, the swipe trail over them, and the bubble over the held key.
  /// A cluster key new to its cell slides in [switchDirection]'s way.
  Widget _keysLayer(
    OskGeometry geometry,
    Size size, {
    required bool deck,
    required int switchDirection,
  }) {
    // One space bar names the layout: the widest, where it is split.
    OskPlacedKey? labelled;
    for (final key in geometry.keys) {
      if (key.spec.control != OskControl.space) continue;
      if (labelled == null || key.rect.width > labelled.rect.width) {
        labelled = key;
      }
    }
    final spaceLabel = deck && _onNextLayout == null ? null : _layoutName;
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
                child: Stack(
                  children: [
                    for (final key in geometry.keys)
                      _placedCap(
                        key,
                        deck: deck,
                        spaceLabel: identical(key, labelled)
                            ? spaceLabel
                            : null,
                        switchDirection: switchDirection,
                      ),
                  ],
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
            _KeyPopupLayer(
              popup: _popup,
              capital: _shift != OskShift.off,
              width: size.width,
              refined: _refined,
              inset: _capInset,
              preset: widget.clusterPreset,
            ),
          ],
        ),
      ),
    );
  }

  /// [key]'s cap where it is drawn: a refined cap stands [_capInset] in
  /// from its row's top and bottom.
  Widget _placedCap(
    OskPlacedKey key, {
    required bool deck,
    required String? spaceLabel,
    required int switchDirection,
  }) {
    final rect = key.rect;
    final drawn = Rect.fromLTRB(
      rect.left,
      rect.top + _capInset,
      rect.right,
      rect.bottom - _capInset,
    );
    // Only this key rebuilds when it is pressed or let go.
    Widget cap = ValueListenableBuilder<bool>(
      valueListenable: _pressed.listenableFor(key.spec),
      builder: (context, pressed, _) => _OskKeyCap(
        spec: key.spec,
        deck: deck,
        refined: _refined,
        keyHeight: drawn.height,
        keyWidth: drawn.width,
        spaceLabel: spaceLabel,
        shift: _shift,
        ctrlArmed: _ctrlArmed,
        altArmed: _altArmed,
        superHeld: _superHeld,
        ctrlOnSymbols: _ctrlOnSymbols,
        enterAction: _enterAction,
        pressed: pressed,
        preset: widget.clusterPreset,
        onActivate: () => _commit(key.spec),
      ),
    );
    if (key.inCluster && key.spec.control != OskControl.clusterSwitch) {
      cap = _ClusterKeyEntrance(direction: switchDirection, child: cap);
    }
    return Positioned.fromRect(
      // A cluster key that changed cell is a new key: it slides in.
      key: key.inCluster ? ValueKey((key.spec, rect)) : null,
      rect: drawn,
      child: cap,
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
                refined: _refined,
              )
            : ValueListenableBuilder<_StripSuggestions>(
                valueListenable: suggestions,
                builder: (context, stripState, _) => _SuggestionStrip(
                  words: stripState.words,
                  autoCommit: stripState.autoCommit,
                  onSelected: _pickSuggestion,
                  shortcuts: shortcuts,
                  onShortcuts: _toggleShortcuts,
                  refined: _refined,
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
