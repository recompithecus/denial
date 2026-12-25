import 'dart:async';

import '../denial_wire.dart' as wire;
import 'context.dart';

/// What Settings does with the plugins' pages.
sealed class DenialPluginPageEvent {
  const DenialPluginPageEvent();
}

/// Settings reads the pages: somebody looks at one. It comes again every few
/// seconds for as long as a page shows.
final class DenialPluginPagesRead extends DenialPluginPageEvent {
  const DenialPluginPagesRead();
}

/// The user pressed a button on a page.
final class DenialPluginPagePress extends DenialPluginPageEvent {
  const DenialPluginPagePress({
    required this.requestId,
    required this.page,
    required this.row,
    required this.action,
    required this.pressId,
  });

  /// What the answer goes to.
  final int requestId;
  final String page;
  final String row;
  final String action;

  /// The same again when Settings repeats this press.
  final String pressId;
}

enum DenialPluginPageOutcome { done, refused, uncertain }

/// The wire between deniald and the pages the shell's plugins have.
final class BridgePluginPagesClient {
  BridgePluginPagesClient(this._context);

  /// As deniald takes it.
  static const _maximumMessageLength = 500;

  final BridgeContext _context;
  final _events = StreamController<DenialPluginPageEvent>.broadcast(sync: true);

  Stream<DenialPluginPageEvent> get events => _events.stream;

  void handleRequest(int requestId, wire.PluginPageRequest request) {
    if (_events.isClosed) return;
    switch (request) {
      case wire.PluginPageRequest(kind: wire.PluginPageRequestKind.Read):
        _events.add(const DenialPluginPagesRead());
      case wire.PluginPageRequest(
            kind: wire.PluginPageRequestKind.Act,
            :final page?,
            :final row?,
            :final action?,
            :final pressId?,
          )
          when requestId > 0:
        _events.add(
          DenialPluginPagePress(
            requestId: requestId,
            page: page,
            row: row,
            action: action,
            pressId: pressId,
          ),
        );
      default:
        _context.codec.rejectedStructuredMessages += 1;
    }
  }

  void answer(int requestId, DenialPluginPageOutcome outcome, String message) {
    if (_context.useControlSocket) return;
    final bytes = _context.codec.encodePluginPageResponse(
      requestId,
      switch (outcome) {
        DenialPluginPageOutcome.done => wire.PluginPageOutcome.Done,
        DenialPluginPageOutcome.refused => wire.PluginPageOutcome.Refused,
        DenialPluginPageOutcome.uncertain => wire.PluginPageOutcome.Uncertain,
      },
      message.length > _maximumMessageLength
          ? '${String.fromCharCodes(message.runes.take(_maximumMessageLength ~/ 2))}…'
          : message,
    );
    if (bytes != null) _context.sendWire(bytes);
  }

  void dispose() => unawaited(_events.close());
}
