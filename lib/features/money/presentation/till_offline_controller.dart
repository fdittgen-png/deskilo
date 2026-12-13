// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- the till selling offline. When a call to the server gets no answer, the till goes on selling for cash from the
// prices it held, records each sale on the device with a number of its own, and looks for its connection again; when it is back the
// sales are sent in order and the answer is shown. Only cash, only in a till session opened before, only the prices the device
// holds: a line it has no price for is not sold. A sale made offline never goes through the online command, and an online sale
// whose answer was lost is never turned into an offline one (it is confirmed, as before).
//
// The controller serves one till session through [TillOfflineHost]: it reads what the till shows, shows what it changes, runs its
// acts in the session's order, and asks it to price the basket again once the connection is back.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/trace/refusal_text.dart' show serverAnswered;
import '../../../core/trace/trace_logger.dart';
import '../domain/counter_till.dart';
import '../domain/till_offline.dart';
import '../domain/till_offline_queue.dart';
import '../domain/till_quantity.dart' show tillAmountSum;
import 'till_offline_mode.dart';
import 'till_state.dart';

/// What the offline selling needs of the till session it serves.
abstract interface class TillOfflineHost {
  TillState get current;
  void show(TillState next);

  /// Runs [work] after the acts before it, as every act of the session does.
  Future<void> serial(Future<void> Function() work);

  /// Prices the basket on the screen again, online.
  Future<void> priceAgain();
  TillPort get port;
  String get workspaceId;
  Duration get callTimeout;
}

class TillOfflineController {
  TillOfflineController(this._host);

  final TillOfflineHost _host;

  /// What the till shows of selling offline.
  final ValueNotifier<TillOfflineStatus> status = ValueNotifier(const TillOfflineStatus());
  TillOfflineKit? _kit;
  String? _sessionId;
  Timer? _timer;
  // #4940 -- the attempt id of the basket on screen: a try again records the same sale once, a new basket gets a new one
  String? _attempt;
  bool _disposed = false;

  void _put(TillOfflineStatus next) {
    if (!_disposed) status.value = next;
  }

  /// The till is left for good: nothing looks for the connection any more.
  void dispose() {
    _disposed = true;
    _stopReconnect();
    status.dispose();
  }

  /// The next customer: the sale just recorded is no longer shown.
  void clearSale() => _put(status.value.copyWith(sale: () => null));

  /// Gives the session what it needs to sell offline in [sessionId], the open session of the till being used; null turns it off.
  void configure(TillOfflineKit? kit, {String? sessionId}) {
    _kit = kit;
    _sessionId = sessionId;
    if (kit == null) _stopReconnect();
  }

  /// Keeps the prices the device falls back on: the ones the till's keys carry, read while the connection is there.
  Future<void> cachePrices(List<TillKey> keys) async {
    final kit = _kit;
    if (kit == null || status.value.active) return;
    try {
      await kit.queue.cachePrices([
        for (final k in keys)
          if (k.grossMinor != null) OfflinePrice(itemId: k.id, name: k.name, unit: k.unit, grossMinor: k.grossMinor!, vatPercent: k.vatPercent),
      ]);
      _put(status.value.copyWith(waiting: kit.queue.pendingCount, unreadable: () => null, report: () => status.value.report ?? _reportOf(kit.queue.unread)));
      // sales that waited since the app was last closed offline are sent now, if the connection is there
      if (kit.queue.hasPending) unawaited(reconnect(force: true));
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state of the device cannot be read', error: e, stackTrace: st);
      _put(status.value.copyWith(unreadable: () => e.kind));
    }
  }

  /// An error that is no answer at all (a timeout, a lost connection): the only kind the till answers by selling offline.
  bool connectionLost(Object e) => _kit != null && _sessionId != null && !status.value.unreadable && !serverAnswered(e);

  Future<bool> enter() async {
    final kit = _kit!;
    try {
      await kit.queue.goOffline(sessionId: _sessionId!, now: kit.now());
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state of the device cannot be read', error: e, stackTrace: st);
      _put(status.value.copyWith(unreadable: () => e.kind));
      return false;
    }
    _put(status.value.copyWith(active: true, waiting: kit.queue.pendingCount));
    _startReconnect();
    return true;
  }

  /// Totals the basket from the prices the device holds; no tax is split (the server does that when it receives the sale).
  void priceLocally(List<TillLine> lines) {
    final kit = _kit!;
    final priced = kit.queue.price([for (final l in lines) OfflineBasketLine(itemId: l.itemId, quantity: l.quantity)]);
    if (priced == null) {
      _host.show(_host.current.copyWith(draft: () => null, problem: () => const TillOfflineNoPrice()));
      return;
    }
    final gross = tillAmountSum(priced.map((l) => l.amountMinor));
    if (gross == null) {
      _host.show(_host.current.copyWith(draft: () => null, problem: () => const OfflineRecordRefused(OfflineRefusal.tooLarge)));
      return;
    }
    final draft = TillDraft(
      receiptId: 'offline',
      revision: 0,
      totals: TillTotals(netMinor: gross, taxMinor: 0, grossMinor: gross, currency: kit.currency),
      lines: [for (final l in priced) TillPricedLine(label: l.name, grossMinor: l.amountMinor, quantity: l.quantity)],
      issueReceipt: 'supported',
    );
    _attempt = null;
    _host.show(_host.current.copyWith(draft: () => draft, problem: () => null));
  }

  /// Takes [givenMinor] in cash for the basket and records the sale on the device, under the next number of its session.
  Future<void> payLocally(int givenMinor) async {
    final kit = _kit!;
    final draft = _host.current.draft;
    if (draft == null || _host.current.sold != null) return;
    if (givenMinor < draft.totals.grossMinor) {
      _host.show(_host.current.copyWith(problem: () => const TillCashShort()));
      return;
    }
    try {
      final sale = await kit.queue.record(
        basket: [for (final l in _host.current.lines) OfflineBasketLine(itemId: l.itemId, quantity: l.quantity)],
        cashGivenMinor: givenMinor,
        now: kit.now(),
        attemptId: _attempt ??= kit.queue.newRequestId(),
      );
      _attempt = null;
      _put(status.value.copyWith(sale: () => sale, waiting: kit.queue.pendingCount));
      _host.show(
        _host.current.copyWith(
          sold: () => TillSold(receiptId: 'offline-${sale.seq}', number: '', totals: draft.totals),
          change: () => sale.changeMinor,
          problem: () => null,
        ),
      );
    } on OfflineRecordRefused catch (e, st) {
      TraceLogger.instance.warn('money', 'an offline sale was refused by the device', error: e, stackTrace: st);
      _host.show(_host.current.copyWith(problem: () => e));
    } on OfflineStoreWriteFailed catch (e, st) {
      // the basket and its attempt stay: paying again keeps the sale once
      TraceLogger.instance.warn('money', 'an offline sale could not be kept on the device', error: e, stackTrace: st);
      _host.show(_host.current.copyWith(problem: () => e));
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state of the device cannot be read', error: e, stackTrace: st);
      _put(status.value.copyWith(unreadable: () => e.kind));
    }
  }

  void _startReconnect() {
    final kit = _kit;
    if (kit == null || _timer != null) return;
    _timer = Timer.periodic(kit.reconnectEvery, (_) => unawaited(reconnect()));
  }

  void _stopReconnect() {
    _timer?.cancel();
    _timer = null;
  }

  /// Looks for the connection; [force] sends what waits even when the till is not offline now. When it is there, sends what waited, in order, and shows what the server answered. A send the server
  /// refuses as a whole (a closed session) keeps its sales on the device for a manager and says so; the till is online again.
  Future<void> reconnect({bool force = false}) => _host.serial(() async {
    final kit = _kit;
    if (kit == null || (!status.value.active && !force) || status.value.syncing) return;
    _put(status.value.copyWith(syncing: true));
    try {
      await _host.port.readiness(_host.workspaceId).timeout(_host.callTimeout);
    } on Object catch (e, st) {
      // still no answer: the till stays offline and looks again
      TraceLogger.instance.warn('money', 'the till is still offline', error: e, stackTrace: st);
      _put(status.value.copyWith(syncing: false));
      return;
    }
    List<OfflineSessionSync>? sessions;
    try {
      sessions = await kit.queue.sync(kit.port, workspaceId: _host.workspaceId, minorDigits: kit.minorDigits).timeout(_host.callTimeout * 4);
    } on Object catch (e, st) {
      // what was answered before is on the device: it is shown once the send is over
      TraceLogger.instance.warn('money', 'the offline sales could not be sent', error: e, stackTrace: st);
      _put(status.value.copyWith(syncing: false, waiting: kit.queue.pendingCount));
      return;
    }
    // #4941 -- a session whose connection was lost keeps the till offline; the others' answers are shown all the same
    final lost = sessions?.any((s) => s.failure != null && !serverAnswered(s.failure!)) ?? false;
    if (!lost) {
      await kit.queue.backOnline();
      _stopReconnect();
    }
    final report = _reportOf(sessions ?? kit.queue.unread);
    _put(
      TillOfflineStatus(
        active: lost && status.value.active,
        waiting: kit.queue.pendingCount,
        sale: status.value.sale,
        report: report ?? status.value.report,
        unreadableKind: status.value.unreadableKind,
      ),
    );
    if (!lost && _host.current.lines.isNotEmpty && _host.current.sold == null) await _host.priceAgain();
  });

  OfflineReport? _reportOf(List<OfflineSessionSync> sessions) {
    final report = OfflineReport(sessions: sessions);
    return sessions.isEmpty || (report.accepted == 0 && report.clean) ? null : report;
  }

  /// The result of the last send has been read.
  void dismissReport() {
    final shown = status.value.report;
    _put(status.value.copyWith(report: () => null));
    final kit = _kit;
    if (kit == null || shown == null) return;
    // #4941 -- read: it leaves the device; a write that fails shows it again next time, nothing is lost
    unawaited(
      kit.queue.reported(shown.sessions).catchError((Object e, StackTrace st) {
        TraceLogger.instance.warn('money', 'the read offline answer stays on the device', error: e, stackTrace: st);
      }),
    );
  }

  /// The offline state on the device could not be read and a manager ([decidedBy]) decided to drop it: it is kept aside with the
  /// decision first, and the till starts its offline state again. A copy that cannot be made drops nothing.
  Future<void> discardStore({String? decidedBy}) async {
    final kit = _kit;
    if (kit == null) return;
    try {
      await kit.queue.discardUnreadable(decidedBy: decidedBy);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the unreadable offline state was not dropped', error: e, stackTrace: st);
      return;
    }
    _put(status.value.copyWith(unreadable: () => null, waiting: 0));
  }

  /// #4962 -- a manager ([decidedBy]) repairs a state that reads but is not consistent: it is kept aside first, every sale told
  /// apart waits once and is sent when the connection is there.
  Future<void> repairStore({String? decidedBy}) async {
    final kit = _kit;
    if (kit == null) return;
    try {
      await kit.queue.repairInconsistent(decidedBy: decidedBy);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state could not be repaired', error: e, stackTrace: st);
      return;
    }
    _put(status.value.copyWith(unreadable: () => null, waiting: kit.queue.pendingCount));
    if (kit.queue.hasPending) unawaited(reconnect(force: true));
  }

  /// #4962 -- the device's storage did not answer: it is read again.
  Future<void> readAgain() async {
    final kit = _kit;
    if (kit == null) return;
    try {
      await kit.queue.load();
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state still cannot be read', error: e, stackTrace: st);
      _put(status.value.copyWith(unreadable: () => e.kind));
      return;
    }
    _put(status.value.copyWith(unreadable: () => null, waiting: kit.queue.pendingCount));
  }
}
