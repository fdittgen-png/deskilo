// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster works offline: an attendance command whose answer never came is kept on the device and delivered
// later with the request id it was first sent with, so the server acts on it once (1097). The server judges it when it
// arrives, never the device's clock: a cancelled place or a right taken away refuses it and the refusal wins. A check-in
// that arrives after the attendance closed becomes one late check-in for the validators (1178, asked with the entry's own
// request id, so delivered twice it is still one request) and is marked "needs review". Only the owner who queued a
// command sends it; the queues of other accounts, installations and businesses stay on the device untouched.
import 'dart:async';
import 'dart:convert';

import '../../../core/backend/connection_outcome.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/roster_outbox.dart';
import '../domain/session_roster.dart';
import '../domain/session_roster_refusal.dart';

class RosterOutbox {
  RosterOutbox(this._store, this._port, {bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final RosterOutboxStore _store;
  final SessionRosterPort _port;
  final bool Function(Object) _isLost;

  // one step at a time: a delivery and a new command never write over each other
  Future<void> _turn = Future<void>.value();

  Future<T> _inTurn<T>(Future<T> Function() act) {
    final result = _turn.then((_) => act());
    _turn = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<List<Object?>> _raw() async {
    final text = await _store.read();
    if (text == null || text.isEmpty) return [];
    try {
      final decoded = jsonDecode(text);
      return decoded is List ? List<Object?>.of(decoded) : [];
    } on FormatException catch (e, st) {
      // not a queue this app wrote: nothing in it can be sent
      TraceLogger.instance.warn('sessions', 'the roster queue on the device is unreadable', error: e, stackTrace: st);
      return [];
    }
  }

  Future<void> _save(List<Object?> raw) => _store.write(raw.isEmpty ? null : jsonEncode(raw));

  /// The commands of [owner], oldest first.
  Future<List<RosterOutboxEntry>> entries(RosterOutboxOwner owner) => _inTurn(() async => [
    for (final raw in await _raw())
      if (RosterOutboxEntry.fromJson(raw) case final e? when owner.owns(e)) e,
  ]);

  /// Keeps [entry] until it is delivered. The same request id is kept once.
  Future<void> queue(RosterOutboxEntry entry) => _inTurn(() async {
    final raw = await _raw();
    if (raw.any((r) => RosterOutboxEntry.fromJson(r)?.requestId == entry.requestId)) return;
    await _save([...raw, entry.toJson()]);
  });

  /// Forgets the "needs review" mark of [requestId] once someone has seen it.
  Future<void> dismiss(RosterOutboxOwner owner, String requestId) => _inTurn(() async {
    final raw = await _raw();
    bool seen(Object? r) => switch (RosterOutboxEntry.fromJson(r)) {
      final e? => owner.owns(e) && e.requestId == requestId && e.mark == RosterOutboxMark.needsReview,
      null => false,
    };
    await _save([for (final r in raw) if (!seen(r)) r]);
  });

  /// Sends [owner]'s unsent commands, oldest first, each with its own request id. It stops at the first one whose answer
  /// does not come (the connection is still gone); that one and the rest wait for the next delivery.
  Future<RosterDelivery> deliver(RosterOutboxOwner owner) => _inTurn(() async {
    var (sent, review, refused, waiting) = (0, 0, 0, 0);
    var offline = false;
    final kept = <Object?>[];
    for (final raw in await _raw()) {
      final e = RosterOutboxEntry.fromJson(raw);
      if (e == null || !owner.owns(e) || e.mark != RosterOutboxMark.unsent || offline) {
        if (e != null && owner.owns(e) && e.mark == RosterOutboxMark.unsent) waiting++;
        kept.add(raw);
        continue;
      }
      switch (await _send(e)) {
        case _Result.sent:
          sent++;
        case _Result.review:
          review++;
          kept.add(e.marked(RosterOutboxMark.needsReview).toJson());
        case _Result.refused:
          refused++;
        case _Result.later:
          waiting++;
          kept.add(raw);
        case _Result.lost:
          offline = true;
          waiting++;
          kept.add(raw);
      }
    }
    await _save(kept);
    return RosterDelivery(sent: sent, review: review, refused: refused, waiting: waiting);
  });

  Future<_Result> _send(RosterOutboxEntry e) async {
    try {
      await switch (e.act) {
        RosterOutboxAct.checkIn => _port.checkIn(e.workspaceId, requestId: e.requestId, bookingId: e.bookingId),
        RosterOutboxAct.notCome || RosterOutboxAct.bookAgain => _port.markAttendance(
          e.workspaceId,
          requestId: e.requestId,
          bookingId: e.bookingId,
          came: e.act == RosterOutboxAct.bookAgain,
        ),
      };
      return _Result.sent;
    } on Object catch (error, st) {
      if (_unanswered(error)) return _Result.lost;
      if (_atRest(error)) return _Result.later;
      if (e.act == RosterOutboxAct.checkIn && _reason(error) == SessionRosterRefusal.closed) return _correct(e);
      TraceLogger.instance.warn('sessions', 'a queued roster command was refused', error: error, stackTrace: st);
      return _Result.refused;
    }
  }

  // the check-in came after the attendance closed: one late check-in for the validators, under the entry's own id
  Future<_Result> _correct(RosterOutboxEntry e) async {
    try {
      await _port.reportLateCheckIn(e.workspaceId, requestId: e.correctionId, bookingId: e.bookingId);
      return _Result.review;
    } on Object catch (error, st) {
      if (_unanswered(error)) return _Result.lost;
      if (_atRest(error)) return _Result.later;
      // the attendance is over but not closed yet: the person is not a no-show yet, so ask again later
      if (_reason(error) == SessionRosterRefusal.notClosed) return _Result.later;
      TraceLogger.instance.warn('sessions', 'a queued late check-in was refused', error: error, stackTrace: st);
      return _Result.refused;
    }
  }

  /// Whether [error] leaves a kept command open: no answer again, or a server that stopped this delivery, while the
  /// command's first answer was lost.
  bool _unanswered(Object error) => _isLost(error) || staysUnknown(error, earlier: true);

  /// Whether [error] only says "not now": the business is at rest, or the server is too busy to look. Nothing was decided about
  /// the command, so it stays on the device for the next delivery, and the commands behind it are still tried.
  static bool _atRest(Object error) => const {DkCode.dkr24, DkCode.dkr25}.contains(serverErrorCode(error));

  static SessionRosterRefusal? _reason(Object error) =>
      serverErrorCode(error) == DkCode.dko14 ? SessionRosterRefusal.ofDetails(serverErrorDetails(error)) : null;
}

enum _Result { sent, review, refused, later, lost }
