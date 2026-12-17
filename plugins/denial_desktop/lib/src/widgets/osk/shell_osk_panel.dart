import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, listEquals, setEquals;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellOskClusterPreset;
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

import 'package:denial_desktop/src/state/reference_shell_metrics.dart';
import 'package:denial_desktop/src/widgets/osk/osk_cluster.dart';
import 'package:denial_desktop/src/widgets/osk/osk_geometry.dart';
import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_layouts.dart';
import 'package:denial_desktop/src/widgets/osk/osk_plan.dart';
import 'package:denial_desktop/src/widgets/osk/osk_rows.dart';

part 'osk_glyphs.dart';
part 'osk_key_cap.dart';
part 'osk_key_popup.dart';
part 'osk_panel_editor.dart';
part 'osk_panel_keys.dart';
part 'osk_panel_layout.dart';
part 'osk_panel_touch.dart';
part 'osk_panel_words.dart';
part 'osk_strip.dart';
part 'osk_swipe.dart';

enum ShellOskKeyAction { text, key, space, backspace, enter, replace }

/// Visual presentation of [ShellOskPanel]: the compact bottom slide-in sheet
/// or the spacious input-deck keyboard with number/function row and full wings.
enum ShellOskPresentation { sheet, deck }

class ShellOskKeyIntent {
  const ShellOskKeyIntent._({
    required this.action,
    this.text,
    this.key,
    this.ctrl = false,
    this.alt = false,
    this.replaced,
  });

  const ShellOskKeyIntent.text(String value)
    : this._(action: ShellOskKeyAction.text, text: value);

  const ShellOskKeyIntent.key(
    String value, {
    bool ctrl = false,
    bool alt = false,
  }) : this._(action: ShellOskKeyAction.key, key: value, ctrl: ctrl, alt: alt);

  const ShellOskKeyIntent.space({bool ctrl = false, bool alt = false})
    : this._(
        action: ShellOskKeyAction.space,
        text: ' ',
        key: 'space',
        ctrl: ctrl,
        alt: alt,
      );

  const ShellOskKeyIntent.backspace({bool ctrl = false, bool alt = false})
    : this._(
        action: ShellOskKeyAction.backspace,
        key: 'BackSpace',
        ctrl: ctrl,
        alt: alt,
      );

  const ShellOskKeyIntent.enter({bool ctrl = false, bool alt = false})
    : this._(
        action: ShellOskKeyAction.enter,
        key: 'Return',
        ctrl: ctrl,
        alt: alt,
      );

  /// Replaces [replaced], the text just before the cursor, with [text].
  const ShellOskKeyIntent.replace(String replaced, String text)
    : this._(action: ShellOskKeyAction.replace, text: text, replaced: replaced);

  final ShellOskKeyAction action;
  final String? text;
  final String? key;
  final bool ctrl;
  final bool alt;
  final String? replaced;
}

/// The word being typed, for suggestions.
class ShellOskWordRequest {
  const ShellOskWordRequest({
    required this.serial,
    required this.word,
    required this.touchX,
    required this.touchY,
    required this.manualCapital,
  });

  final int serial;
  final String word;

  /// Where each letter's key was touched, in key pitches from its center;
  /// NaN when unknown. One per character, or both empty.
  final List<double> touchX;
  final List<double> touchY;

  /// The user capitalized the first letter, not automatic capitals.
  final bool manualCapital;
}

/// A finger's path across the letters, from touch down to lift.
class ShellOskSwipe {
  const ShellOskSwipe({
    required this.serial,
    required this.x,
    required this.y,
    required this.milliseconds,
  });

  /// Shares [ShellOskWordRequest.serial]'s count: the newest request wins.
  final int serial;

  /// One entry per sample: [x] in letter pitches right of the center of the
  /// top letter row's first key, [y] in row pitches below it,
  /// [milliseconds] since the finger landed, never decreasing.
  final List<double> x;
  final List<double> y;
  final List<int> milliseconds;
}

/// The software keyboard's keys.
///
/// One recognizer takes every touch on the panel and maps it to the key
/// whose square band contains it, gaps and margins included. A key types
/// when its finger lifts, or when the next finger lands first. Shift and
/// Backspace act as soon as they are touched.
///
/// With [predictions] the panel shows suggestions for the word being typed
/// above the keys, corrects a mistyped word when a space or punctuation
/// follows it, and undoes that correction on the next Backspace.
///
/// With [onSwipe] too, a finger that lands on a letter and travels past its
/// neighbours swipes instead of typing: it leaves a trail in the accent
/// color, and its path goes to [onSwipe] when it lifts.
///
/// A sheet splits into two halves at its edges when a thumb at one edge
/// cannot reach the middle, or when full-width keys would be flat slabs
/// (see [oskPlan]). The halves hold the keys of the [clusterPreset]
/// between them where they fit; its first key switches the preset, by a
/// tap to the next or by a list a long press opens, through
/// [onClusterPreset].
///
/// Esc, Tab, Ctrl, Alt and the four arrows sit in a row above the keys of
/// a full-width sheet while [shortcuts]; a split sheet's row holds the
/// cluster keys that did not fit. A key at the strip's right end shows and
/// hides that row. Ctrl and Alt hold for the next key; Backspace and the
/// arrows repeat while held.
///
/// The letters follow [layout]. With [onNextLayout] a language key beside
/// the numbers key switches to the next layout, and the space bar names
/// the current one, [layoutName].
class ShellOskPanel extends StatefulWidget {
  const ShellOskPanel({
    super.key,
    this.presentation = ShellOskPresentation.sheet,
    this.layout,
    this.layoutName,
    this.onNextLayout,
    this.onKey,
    this.onSuperChanged,
    this.onKeyDown,
    this.onSwipeKey,
    this.autocorrect = true,
    this.showKeyPopup = true,
    this.textInputState,
    this.textInputStates,
    this.predictions,
    this.onPredict,
    this.onSwipe,
    this.inputMethodPanels,
    this.onCandidate,
    this.onCandidatePage,
    this.inputMethodPanel = DenialInputMethodPanel.empty,
    this.onInputMethod,
    this.shortcuts = false,
    this.onShortcutsChanged,
    this.onStripDragStart,
    this.onStripDragUpdate,
    this.onStripDragEnd,
    this.onStripDragCancel,
    this.clusterPreset = ShellOskClusterPreset.dpad,
    this.onClusterPreset,
    this.onLongPress,
  });

  final ShellOskPresentation presentation;

  /// The letters to show; US QWERTY without one.
  final OskLetterLayout? layout;
  final String? layoutName;
  final VoidCallback? onNextLayout;

  final ValueChanged<ShellOskKeyIntent>? onKey;

  /// Press/release lifecycle for the Super key (tap opens launcher, hold chords
  /// with other keys for compositor shortcuts).
  final ValueChanged<bool>? onSuperChanged;

  /// A finger landed on a key.
  final VoidCallback? onKeyDown;

  /// A swiping finger crossed onto another letter.
  final VoidCallback? onSwipeKey;

  /// A held key opened its accents or the preset list, or armed Ctrl;
  /// [onKeyDown] without it.
  final VoidCallback? onLongPress;

  /// Replaces a mistyped word with its top correction on space or punctuation.
  final bool autocorrect;

  /// Shows a key bubble above the finger while a key is pressed.
  final bool showKeyPopup;

  /// Initial editor state when the keyboard mounts; [textInputStates] delivers
  /// subsequent updates.
  final DenialTextInputState? textInputState;

  /// The focused editor's state; its content type drives automatic
  /// capitals and the first layer.
  final Stream<DenialTextInputState>? textInputStates;

  /// Answers to [onPredict]. Without them the panel has no strip.
  final Stream<DenialTextPrediction>? predictions;
  final ValueChanged<ShellOskWordRequest>? onPredict;
  final ValueChanged<ShellOskSwipe>? onSwipe;

  /// An input method's candidates while it composes: the strip shows them
  /// in place of suggestions, and [onCandidate] picks one by its index.
  /// [onCandidatePage] turns forward with true.
  final Stream<DenialInputMethodPanel>? inputMethodPanels;
  final ValueChanged<int>? onCandidate;
  final ValueChanged<bool>? onCandidatePage;

  /// The input method panel when the keyboard opens; [inputMethodPanels]
  /// brings its changes.
  final DenialInputMethodPanel inputMethodPanel;

  /// Makes fcitx's input method of this name the active one. With it, while
  /// fcitx composes the editor and has two or more input methods, the
  /// language key cycles them in place of [onNextLayout], the space bar
  /// names the active one, and the letters follow its layout.
  final ValueChanged<String>? onInputMethod;

  /// The panel shows its row of shortcut keys.
  final bool shortcuts;
  final ValueChanged<bool>? onShortcutsChanged;

  /// Vertical drags on the suggestion strip close the sheet alongside the
  /// handle directly above it.
  final VoidCallback? onStripDragStart;
  final ValueChanged<double>? onStripDragUpdate;
  final ValueChanged<double>? onStripDragEnd;
  final VoidCallback? onStripDragCancel;

  /// The keys a split sheet shows between its halves.
  final ShellOskClusterPreset clusterPreset;
  final ValueChanged<ShellOskClusterPreset>? onClusterPreset;

  @override
  State<ShellOskPanel> createState() => _ShellOskPanelState();
}

enum _AutoCapitals { none, sentences, words }

/// zwp_text_input_v3 content hints and purposes the panel acts on.
abstract final class _ContentType {
  static const hintCompletion = 0x1;
  static const hintSpellcheck = 0x2;
  static const hintAutoCapitalization = 0x4;
  static const hintLowercase = 0x8;
  static const hintUppercase = 0x10;
  static const hintTitlecase = 0x20;
  static const hintHidden = 0x40;
  static const hintSensitive = 0x80;
  static const hintLatin = 0x100;
  static const hintMultiline = 0x200;

  static const purposeNormal = 0;
  static const purposeAlpha = 1;
  static const purposeName = 7;
  static const numericPurposes = {2, 3, 4, 9};
}

class _Autocorrection {
  const _Autocorrection(this.typed, this.correction, this.separator);

  final String typed;
  final String correction;
  final String separator;
}

class _SwipedWord {
  const _SwipedWord(this.prefix, this.word, this.alternatives);

  final String prefix;
  final String word;
  final List<String> alternatives;
}

class _StripSuggestions {
  const _StripSuggestions({required this.words, this.autoCommit = false});

  const _StripSuggestions.empty() : words = const [], autoCommit = false;

  final List<String> words;

  /// True when Space or punctuation automatically commits [words.first].
  final bool autoCommit;
}

/// Height of the deck's top number/function row relative to the bottom row.
const _deckTopRow = 0.84;

const _separators = ' \n.,!?;:';
const _punctuation = '.,!?;:';

const _shiftDoubleTap = Duration(milliseconds: 350);
const _longPress = Duration(milliseconds: 450);
const _repeatDelay = Duration(milliseconds: 400);
const _repeatInterval = Duration(milliseconds: 55);
const _editorSyncGrace = Duration(milliseconds: 200);

/// How far a finger travels from where it landed, in key pitches, before
/// it swipes: past the next key, so a finger that slides onto its
/// neighbour still types the neighbour.
const _swipeStart = 1.0;

/// Samples kept of one swipe; deniald takes no more.
const _swipeSamples = 4096;

bool _isWordCharacter(String character) =>
    character == "'" || character.toLowerCase() != character.toUpperCase();

const _unknownTouch = Offset(double.nan, double.nan);

final _usLayout = oskLetterLayout('us', '');

String _dropLastCodePoint(String text) {
  if (text.isEmpty) return text;
  final last = text.codeUnitAt(text.length - 1);
  final drop = text.length >= 2 && last >= 0xDC00 && last <= 0xDFFF ? 2 : 1;
  return text.substring(0, text.length - drop);
}

class _ShellOskPanelState extends State<ShellOskPanel> {
  late final _OskTouchRecognizer _recognizer = _OskTouchRecognizer(this);
  final _pressed = _PressedKeys();
  final _popup = ValueNotifier<_Bubble?>(null);
  final _trail = _SwipeTrail();
  final _touches = <int, _Touch>{};
  OskGeometry? _geometry;
  bool _visible = true;

  OskLayer _layer = OskLayer.letters;
  OskShift _shift = OskShift.off;

  /// Shift was set by automatic capitals, which may also clear it.
  bool _shiftAutomatic = false;
  bool _ctrlArmed = false;
  bool _altArmed = false;
  final _superHolders = <int>{};
  bool get _superHeld => _superHolders.isNotEmpty;

  /// Ctrl shows on the symbols key, which a long press armed it from: no
  /// Ctrl key is on screen.
  bool _ctrlOnSymbols = true;
  Duration? _lastShiftDown;
  Timer? _repeat;

  /// The sheet's refined caps, drawn [_capInset] in from their rows.
  bool _refined = false;
  double _capInset = 0;

  /// The preset the switch asked for, and the way the cluster's keys slide
  /// in when it comes: 1 forward, -1 back.
  ShellOskClusterPreset? _switchTarget;
  int _switchDirection = 0;

  StreamSubscription<DenialTextInputState>? _inputSubscription;
  DenialTextInputState? _input;

  /// The end of what was typed into the focused editor, as far as the panel
  /// knows, and whether it reaches back to the editor's activation.
  String _typed = '';
  bool _typedFromStart = false;

  /// True once [_typed] has held known text in this editor session (typed or
  /// reported by the editor), so extra Backspaces at empty keep start-of-field
  /// capitalization instead of treating the box as unknown pre-existing text.
  bool _typedSinceBegin = false;

  StreamSubscription<DenialTextPrediction>? _predictionSubscription;
  final _strip = ValueNotifier<_StripSuggestions>(
    const _StripSuggestions.empty(),
  );
  int _predictionSerial = 0;

  StreamSubscription<DenialInputMethodPanel>? _candidateSubscription;
  final _candidates = ValueNotifier<DenialInputMethodPanel>(
    DenialInputMethodPanel.empty,
  );

  /// The word last asked about, and its answer once it came.
  String? _requestedWord;
  DenialTextPrediction? _prediction;

  /// Where each letter of the current word was touched; see
  /// [ShellOskWordRequest.touchX].
  final _wordTouches = <Offset>[];
  bool _wordManualCapital = false;
  Set<String> _languages = const {};
  final _rejectedCorrections = <String>{};
  _Autocorrection? _undo;
  _SwipedWord? _swiped;
  bool _autoSpace = false;
  final _lastOskEdit = Stopwatch();
  int? _pendingSwipeSerial;
  OskShift _pendingSwipeShift = OskShift.off;

  /// [setState] for the extensions in this library's parts, which may not
  /// call the protected member themselves.
  void _rebuild(VoidCallback change) => setState(change);

  @override
  void initState() {
    super.initState();
    if (widget.textInputState != null) {
      _input = widget.textInputState;
      _beginEditor();
    }
    _inputSubscription = widget.textInputStates?.listen(_handleInput);
    _listenPredictions();
    _listenCandidates();
  }

  @override
  void didUpdateWidget(ShellOskPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.textInputStates != widget.textInputStates) {
      unawaited(_inputSubscription?.cancel());
      _inputSubscription = widget.textInputStates?.listen(_handleInput);
    }
    if (oldWidget.predictions != widget.predictions) {
      unawaited(_predictionSubscription?.cancel());
      _listenPredictions();
    }
    if (oldWidget.inputMethodPanels != widget.inputMethodPanels) {
      unawaited(_candidateSubscription?.cancel());
      _listenCandidates();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    // The mobile sheet is retained while hidden: each showing starts fresh.
    _releaseAll();
    _beginEditor();
  }

  @override
  void dispose() {
    unawaited(_inputSubscription?.cancel());
    unawaited(_predictionSubscription?.cancel());
    unawaited(_candidateSubscription?.cancel());
    _releaseAll();
    _recognizer.dispose();
    _pressed.dispose();
    _popup.dispose();
    _trail.dispose();
    _strip.dispose();
    _candidates.dispose();
    super.dispose();
  }

  (OskLetterLayout, bool)? _lettersFor;
  List<OskRowData> _letters = const [];

  @override
  Widget build(BuildContext context) {
    final deck = widget.presentation == ShellOskPresentation.deck;
    final suggestions =
        widget.predictions == null && widget.inputMethodPanels == null
        ? null
        : _strip;
    _refined = !deck;
    final family = deck
        ? null
        : ReferenceShellMetrics.oskSheet(
            MediaQuery.sizeOf(context),
            shortcuts: widget.shortcuts,
            preset: widget.clusterPreset,
          ).family;
    final switched = widget.clusterPreset == _switchTarget;
    final switchDirection = switched ? _switchDirection : 0;
    if (switched) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _switchTarget = null);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final stripHeight = suggestions == null
            ? 0.0
            : deck
            ? (constraints.maxHeight * 0.13)
                  .clamp(38.0, ReferenceShellMetrics.oskSuggestionStripHeight)
                  .toDouble()
            : ReferenceShellMetrics.oskSuggestionStripHeight;
        final size = Size(
          constraints.maxWidth,
          math.max(0, constraints.maxHeight - stripHeight),
        );
        final OskGeometry geometry;
        bool? stripShortcuts;
        if (family == null) {
          geometry = _layoutDeck(constraints, size, strip: suggestions != null);
          _capInset = 0;
        } else {
          final plan = _plan(constraints.biggest, family, stripHeight);
          geometry = _layoutSheet(plan, size);
          _capInset = plan.inset;
          stripShortcuts = plan.toggle ? widget.shortcuts : null;
        }
        _geometry = geometry;
        // Ctrl shows on the symbols key while no Ctrl key is on screen.
        _ctrlOnSymbols = !geometry.keys.any(
          (key) => key.spec.control == OskControl.ctrl,
        );
        final keys = _keysLayer(
          geometry,
          size,
          deck: deck,
          switchDirection: switchDirection,
        );
        if (suggestions == null) return keys;
        return Column(
          children: [
            _stripLayer(
              suggestions,
              stripHeight,
              shortcuts: stripShortcuts,
              deck: deck,
            ),
            keys,
          ],
        );
      },
    );
  }
}
