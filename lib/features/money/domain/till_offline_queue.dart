// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- what the till keeps on the device while it is offline: the prices it held when it went offline, the device
// sequence number of each session, and the cash sales not yet sent. It totals a basket from those prices only, refuses what the
// server would refuse anyway (a line with no price, a quantity that is not one, cash short of the total), and sends the sales in
// order under the request id each was made with, so a retry never counts one twice. The sales are wiped from the device once the
// server has answered all of them; the device's own name stays (no card data is ever held here).
//
// Three things the device never does: it never numbers a sale with a number another device of the session may hold (the sequence is
// per device, and the device names itself in every sale), it never drops sales of one session because the till moved to another
// (each session keeps its own sales and numbers until the server has answered them), and it never writes over a store it could not
// read (the sales in it would be lost): it refuses to go on until someone decides.
import 'dart:async' show FutureOr;
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';
import 'till_offline.dart';
import 'till_offline_store.dart';
import 'till_offline_sync.dart';
import 'till_quantity.dart';

export 'till_offline_store.dart';
export 'till_offline_sync.dart' show OfflineSessionSync, OfflineSyncNoProgress;

/// One line the till asks to ring up offline: an item and its exact quantity text.
class OfflineBasketLine {
  const OfflineBasketLine({required this.itemId, required this.quantity});

  final String itemId;
  final String quantity;
}

class TillOfflineQueue {
  TillOfflineQueue({required this.store, required this.newRequestId});

  static const int _version = 2;
  static const int _batch = 200;

  // how often a change is made again on what another instance wrote before it is given up (as a failed write)
  static const int _writerTries = 5;

  final OfflineStore store;

  /// A new random id as text (a request id, and the device's own name).
  final String Function() newRequestId;

  String? _deviceId;
  String? _current;
  final Map<String, OfflineLane> _lanes = {};
  final Map<String, OfflinePrice> _prices = {};
  bool _loaded = false;

  // #4940 -- the state as the store last held it for certain; a write that fails is undone back to it. Null: nothing stored yet.
  String? _committed;
  // a write failed and the store could not be read back: what it holds is unknown until it is read again
  bool _uncertain = false;
  Future<void> _turn = Future<void>.value();
  // sales a repair held back: two different sales under one number
  int _held = 0;

  /// The till session being sold in, or null.
  String? get sessionId => _current;

  /// The name of this device, the same for as long as the store holds it; null before the first load.
  String? get deviceId => _deviceId;
  DateTime? get offlineSince => _lane?.since;

  /// The sales of the current session waiting to be sent.
  List<OfflineSale> get pending => List.unmodifiable(_lane?.pending ?? const <OfflineSale>[]);

  /// Whether any session of this device has sales waiting.
  bool get hasPending => _lanes.values.any((l) => l.pending.isNotEmpty);

  /// How many sales wait to be sent, in every session of the device.
  int get pendingCount => _lanes.values.fold(0, (a, l) => a + l.pending.length);
  Map<String, OfflinePrice> get prices => Map.unmodifiable(_prices);

  /// What the sales waiting add up to: the cash that is in the drawer and not yet on the server (every session of the device).
  int get pendingKeptMinor => _lanes.values.fold(0, (a, l) => a + l.pending.fold(0, (b, s) => b + s.totalMinor));

  OfflineLane? get _lane => _current == null ? null : _lanes[_current];

  Future<void> load() async {
    if (_loaded && !_uncertain) return;
    if (_uncertain) _forget();
    final String? raw;
    try {
      raw = await store.read();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state could not be read from the device', error: e, stackTrace: st);
      throw const OfflineStoreUnreadable(OfflineUnreadableKind.unavailable);
    }
    _committed = raw;
    _uncertain = false;
    if (raw != null) _readOrRefuse(raw);
    _deviceId ??= newRequestId();
    _loaded = true;
    for (final lane in _lanes.values) {
      // sales made before devices named themselves are this device's now: one name for every number of a session
      for (var i = 0; i < lane.pending.length; i++) {
        if (lane.pending[i].deviceId == null) lane.pending[i] = lane.pending[i].madeBy(_deviceId!);
      }
    }
  }

  // #4962 -- reads [raw] or refuses with why; whatever the store holds stays where it is. The trace names the kind of fault only:
  // a parse error quotes the text, and the text holds sales.
  void _readOrRefuse(String raw, {bool repair = false}) {
    try {
      _read(jsonDecode(raw), repair: repair);
    } on Object catch (e, st) {
      _forget();
      // the error passed on names the fault only: a parse error's own text quotes the state
      TraceLogger.instance.warn('money', 'the offline state is not readable', error: StateError('offline state: ${e.runtimeType}'), stackTrace: st);
      if (e is OfflineStoreUnreadable) rethrow;
      throw const OfflineStoreUnreadable();
    }
  }

  void _read(Object? json, {bool repair = false}) {
    final r = JsonReader.of(json, context: 'offline.state');
    final version = r.integer('v');
    if (version > _version) throw const OfflineStoreUnreadable(OfflineUnreadableKind.newerVersion);
    if (version != 1 && version != _version) throw const FormatException('offline state version');
    for (final p in r.listOrAbsent('prices')) {
      final price = OfflinePrice.fromJson(p);
      _prices[price.itemId] = price;
    }
    if (version == 1) {
      // one session, as the first release kept it
      final id = r.stringOrNull('session_id');
      if (id != null) _readLane(id, r, repair);
      _current = id;
    } else {
      _deviceId = r.stringOrNull('device_id');
      for (final l in r.listOrAbsent('lanes')) {
        final lane = JsonReader.of(l, context: 'offline.lane');
        _readLane(lane.string('session_id'), lane, repair);
      }
      _current = r.stringOrNull('current');
    }
    for (final lane in _lanes.values) {
      _checkLane(lane, repair);
    }
  }

  // #4962 -- a lane holds each sale once, a number per sale, its next number after them, and its offline time when sales wait.
  // Repairing keeps what it can tell apart and holds back two different sales under one number.
  void _checkLane(OfflineLane lane, bool repair) {
    final ids = <String>{};
    final unique = lane.pending.every((s) => ids.add(s.requestId));
    // a sale written twice is one sale; two different sales under one number are ambiguous
    final bySeq = <int, Set<String>>{};
    for (final s in lane.pending) {
      bySeq.putIfAbsent(s.seq, () => {}).add(s.requestId);
    }
    final ambiguous = {for (final e in bySeq.entries) if (e.value.length > 1) e.key};
    final last = lane.pending.fold(0, (a, s) => s.seq > a ? s.seq : a);
    final consistent = unique && ambiguous.isEmpty && lane.nextSeq > last && (lane.pending.isEmpty || lane.since != null);
    if (consistent) return;
    if (!repair) throw const OfflineStoreUnreadable(OfflineUnreadableKind.inconsistent);
    final seen = <String>{};
    lane.pending.retainWhere((s) => seen.add(s.requestId));
    _held += lane.pending.where((s) => ambiguous.contains(s.seq)).length;
    lane.pending.removeWhere((s) => ambiguous.contains(s.seq));
    if (lane.nextSeq <= last) lane.nextSeq = last + 1;
    if (lane.pending.isNotEmpty && lane.since == null) {
      lane.since = lane.pending.map((s) => s.occurredAt).reduce((a, b) => a.isBefore(b) ? a : b);
    }
  }

  void _readLane(String id, JsonReader j, bool repair) {
    final since = j.stringOrNull('offline_since');
    final twice = _lanes[id];
    if (twice != null && !repair) throw const OfflineStoreUnreadable(OfflineUnreadableKind.inconsistent);
    // a session written twice is one session when repaired: its sales together, its later number and earlier time
    final lane = twice ?? OfflineLane(id);
    final next = j.intOrNull('next_seq') ?? 1;
    final at = since == null ? null : DateTime.parse(since).toUtc();
    lane
      ..nextSeq = next > lane.nextSeq ? next : lane.nextSeq
      ..since = lane.since == null || (at != null && at.isBefore(lane.since!)) ? at ?? lane.since : lane.since;
    for (final s in j.listOrAbsent('sales')) {
      lane.pending.add(OfflineSale.fromJson(s));
    }
    for (final r in j.listOrAbsent('told')) {
      lane.told.add(OfflineSaleResult.fromJson(r));
    }
    lane.gaps = [
      for (final g in j.listOrAbsent('gaps'))
        if (g is int) g else throw const FormatException('offline gap'),
    ];
    final told = j.stringOrNull('told_since');
    lane.toldSince = told == null ? null : DateTime.parse(told).toUtc();
    _lanes[id] = lane;
  }

  void _forget() {
    _lanes.clear();
    _prices.clear();
    _current = null;
    _loaded = false;
  }

  /// #4940 -- makes a change and writes it, and only then is it the device's. [apply] makes the change on the state as the store
  /// holds it; it may run again. #4960 -- when another writer of the store (a second app instance) wrote since this one read,
  /// its state stands: it is read again and [apply] made on it, so neither instance's sales are written over and every number is
  /// taken from what is stored. A write that fails is read back: when the store holds the new state it stands; otherwise the state
  /// goes back to what was kept and [OfflineStoreWriteFailed] is thrown.
  Future<void> _save(void Function() apply) => _inTurn(() => _saveNow(apply));

  // one at a time in this instance: each change is made on what the one before it kept, and a failed one does not stop the next
  Future<T> _inTurn<T>(FutureOr<T> Function() act) {
    final turn = _turn.then((_) => act());
    _turn = turn.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return turn;
  }

  Future<void> _saveNow(void Function() apply) async {
    for (var tries = 1; ; tries++) {
      apply();
      final next = _encode();
      final bool landed;
      try {
        landed = await store.writeIf(_committed, next);
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'the offline state could not be written', error: e, stackTrace: st);
        return _readBack(next);
      }
      if (landed) {
        _committed = next;
        return;
      }
      // another instance wrote since: start again from what the store holds now
      _forget();
      await load();
      if (tries == _writerTries) throw const OfflineStoreWriteFailed();
    }
  }

  Future<void> _readBack(String next) async {
    String? held;
    try {
      held = await store.read();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state could not be read back after a failed write', error: e, stackTrace: st);
      _uncertain = true;
    }
    if (!_uncertain && held == next) {
      _committed = next;   // the write landed; only its answer was lost
      return;
    }
    final device = _deviceId;
    _forget();
    final kept = _committed;
    if (kept != null) _read(jsonDecode(kept));
    _deviceId ??= device;
    _loaded = !_uncertain;
    throw const OfflineStoreWriteFailed();
  }

  String _encode() => jsonEncode({
    'v': _version,
    'device_id': _deviceId,
    'current': _current,
    'prices': [for (final p in _prices.values) p.toJson()],
    'lanes': [
      for (final l in _lanes.values)
        {
          'session_id': l.sessionId,
          'next_seq': l.nextSeq,
          'offline_since': l.since?.toUtc().toIso8601String(),
          'sales': [for (final s in l.pending) s.toJson()],
          if (l.told.isNotEmpty) 'told': [for (final r in l.told) r.toJson()],
          if (l.gaps.isNotEmpty) 'gaps': l.gaps,
          if (l.toldSince != null) 'told_since': l.toldSince!.toUtc().toIso8601String(),
        },
    ],
  });

  /// Drops what the device holds when it could not be read: the one way past [OfflineStoreUnreadable], taken on someone's decision.
  ///
  /// #4962 -- the state is first kept aside, as it was, with the decision ([decidedBy], the kind, the sales it was known to hold):
  /// a discard that is interrupted, or a device without room for the copy, drops nothing. A newer app's state and storage that
  /// did not answer are not discarded ([OfflineRecoveryRefused]).
  Future<void> discardUnreadable({String? decidedBy}) async {
    final kind = await _unreadableKind();
    if (kind == null) return;
    if (kind == OfflineUnreadableKind.newerVersion || kind == OfflineUnreadableKind.unavailable) throw OfflineRecoveryRefused(kind);
    final raw = (await store.read())!;
    int? known;
    try {
      _readOrRefuse(raw, repair: true);
      known = pendingCount;
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state to discard is not readable: what it held is not known', error: e, stackTrace: st);
      known = null;
    }
    _forget();
    await store.keepAside(raw, jsonEncode({'decision': 'discard', 'kind': kind.name, 'decided_by': decidedBy, 'known_pending': known}));
    await store.wipe();
    _committed = null;
    _held = 0;
  }

  /// #4962 -- repairs a state that is readable but not consistent: the state is kept aside as it was, then every sale it can tell
  /// apart waits to be sent once (the server answers a request id it already has as a replay, never a second sale), the numbers
  /// go on after the last, and two different sales under one number are held back in the copy. Only for
  /// [OfflineUnreadableKind.inconsistent] ([OfflineRecoveryRefused] otherwise).
  Future<OfflineRepair> repairInconsistent({String? decidedBy}) async {
    final kind = await _unreadableKind();
    if (kind != OfflineUnreadableKind.inconsistent) throw OfflineRecoveryRefused(kind ?? OfflineUnreadableKind.corrupt);
    final raw = (await store.read())!;
    _forget();
    _held = 0;
    _readOrRefuse(raw, repair: true);
    final held = _held;
    await store.keepAside(raw, jsonEncode({'decision': 'repair', 'kind': kind!.name, 'decided_by': decidedBy, 'held': held}));
    _committed = raw;
    _deviceId ??= newRequestId();
    _loaded = true;
    await _save(() {});
    return OfflineRepair(kept: pendingCount, held: held);
  }

  // why the store cannot be read now, or null when it can
  Future<OfflineUnreadableKind?> _unreadableKind() async {
    _forget();
    try {
      await load();
      return null;
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline state cannot be read', error: e, stackTrace: st);
      return e.kind;
    }
  }

  /// The till is online: the prices it will fall back on are the ones it just read.
  Future<void> cachePrices(Iterable<OfflinePrice> prices) async {
    await load();
    await _save(() {
      _prices
        ..clear()
        ..addEntries([for (final p in prices) MapEntry(p.itemId, p)]);
    });
  }

  /// The till lost its connection in [sessionId] at [now]. Sales already waiting keep their numbers, in that session and in any
  /// other the device holds; a session the device has not sold in starts at 1.
  Future<void> goOffline({required String sessionId, required DateTime now}) async {
    await load();
    await _save(() {
      _lanes.putIfAbsent(sessionId, () => OfflineLane(sessionId)).since ??= now.toUtc();
      _current = sessionId;
    });
  }

  /// Totals [basket] on the cached prices, or null when a line has no price or no valid quantity.
  List<OfflineLine>? price(List<OfflineBasketLine> basket) {
    if (basket.isEmpty) return null;
    final lines = <OfflineLine>[];
    for (final b in basket) {
      final price = _prices[b.itemId];
      if (price == null || tillLineAmount(price.grossMinor, b.quantity) == null) return null;
      lines.add(OfflineLine(itemId: b.itemId, name: price.name, quantity: b.quantity, unitMinor: price.grossMinor, vatPercent: price.vatPercent));
    }
    return lines;
  }

  /// Records a cash sale of [basket] with [cashGivenMinor] handed over, under [attemptId] when the till gives one (it keeps one per
  /// basket, so a try again after [OfflineStoreWriteFailed] or a restart finds the sale already kept and makes no second one).
  /// Throws [OfflineRecordRefused] and records nothing when it cannot be made.
  Future<OfflineSale> record({
    required List<OfflineBasketLine> basket,
    required int cashGivenMinor,
    required DateTime now,
    String? attemptId,
  }) async {
    await load();
    OfflineSale? made;
    await _save(() => made = _make(basket, cashGivenMinor, now, attemptId));
    return made!;
  }

  // the sale of [basket] on the state as it is now, or the one already kept under [attemptId]
  OfflineSale _make(List<OfflineBasketLine> basket, int cashGivenMinor, DateTime now, String? attemptId) {
    if (attemptId != null) {
      for (final l in _lanes.values) {
        for (final s in l.pending) {
          if (s.requestId == attemptId) return s;
        }
      }
    }
    final lane = _lane;
    if (lane == null || basket.isEmpty) throw const OfflineRecordRefused(OfflineRefusal.empty);
    for (final b in basket) {
      if (!_prices.containsKey(b.itemId)) throw const OfflineRecordRefused(OfflineRefusal.noPrice);
      if (tillQuantityOf(b.quantity) == null) throw const OfflineRecordRefused(OfflineRefusal.badQuantity);
    }
    final lines = price(basket);
    if (lines == null) throw const OfflineRecordRefused(OfflineRefusal.badQuantity);
    // #4942 -- a total above what a sale holds exactly is refused before any cash is taken
    final total = tillAmountSum(lines.map((l) => l.amountMinor));
    if (total == null) throw const OfflineRecordRefused(OfflineRefusal.tooLarge);
    if (cashGivenMinor < total) throw const OfflineRecordRefused(OfflineRefusal.cashShort);
    final sale = OfflineSale(
      seq: lane.nextSeq,
      requestId: attemptId ?? newRequestId(),
      occurredAt: now.toUtc(),
      lines: lines,
      cashGivenMinor: cashGivenMinor,
      changeMinor: cashGivenMinor - total,
      deviceId: _deviceId,
    );
    // another tab may have sent everything and ended the offline time: it begins again, or the state would be unreadable
    lane.since ??= sale.occurredAt;
    lane.nextSeq++;
    lane.pending.add(sale);
    return sale;
  }

  /// The connection is back and nothing waits in a session: its offline period is over.
  Future<void> backOnline() async {
    await load();
    await _save(() {
      for (final lane in _lanes.values) {
        if (lane.pending.isEmpty) lane.since = null;
      }
    });
  }

  /// Sends what waits, session by session and in order, [_batch] at a time, under the request id each sale was made with. Once the
  /// server has answered a sale, accepted or refused, it leaves the device; the rest goes again under the same ids. #4941 -- every
  /// session is tried and reported on its own: its answers, the numbers the server last found missing in it, and why its send
  /// stopped (a closed session, a lost connection), which never holds the other sessions back. What the server answered is kept on
  /// the device until it has been read ([reported]). Returns every session with something to say, or null when nothing was sent.
  Future<List<OfflineSessionSync>?> sync(TillOfflinePort port, {required String workspaceId, required int minorDigits}) async {
    await load();
    final sends = <String, OfflineLaneSend>{};
    for (final lane in await _keptToSend()) {
      sends[lane.sessionId] = await sendOfflineSession(
        port,
        workspaceId: workspaceId,
        lane: lane,
        minorDigits: minorDigits,
        batch: _batch,
      );
    }
    if (sends.isEmpty) return null;
    await _save(() {
      for (final lane in _lanes.values) {
        final send = sends[lane.sessionId];
        if (send != null && (send.results.isNotEmpty || send.gaps != null)) {
          lane.toldSince ??= lane.since;
          lane.pending.removeWhere((s) => send.answered.contains(s.requestId));
          lane.told
            ..removeWhere((r) => send.answered.contains(r.requestId))
            ..addAll(send.results);
          lane.gaps = send.gaps ?? lane.gaps;
        }
        if (lane.pending.isEmpty) lane.since = null;
      }
    });
    return [
      for (final lane in _lanes.values)
        if (sends.containsKey(lane.sessionId) || lane.unread) lane.report(failure: sends[lane.sessionId]?.failure),
    ];
  }

  // What is stored and waits, taken between two changes: a sale still being written may yet be refused or take another number.
  Future<List<OfflineLane>> _keptToSend() => _inTurn(() => [
    for (final l in _lanes.values)
      if (l.pending.isNotEmpty && l.since != null) l.toSend(),
  ]);

  /// #4961 -- what this device sold offline in [sessionId] and has not sent: how many sales and their cash. Only this device's:
  /// another device of the session keeps its own.
  ({int count, int minor}) waitingIn(String sessionId) {
    final waiting = _lanes[sessionId]?.pending ?? const <OfflineSale>[];
    return (count: waiting.length, minor: waiting.fold(0, (a, s) => a + s.totalMinor));
  }

  /// #4941 -- what the server answered and has not been read yet, session by session (it survives closing the app).
  List<OfflineSessionSync> get unread => [for (final lane in _lanes.values) if (lane.unread) lane.report()];

  /// #4941 -- [shown] has been read: its answers and gaps leave the device; an answer that came after it stays.
  Future<void> reported(List<OfflineSessionSync> shown) => _save(() {
    for (final s in shown) {
      final lane = _lanes[s.sessionId];
      if (lane == null) continue;
      final ids = {for (final r in s.results) r.requestId};
      lane.told.removeWhere((r) => ids.contains(r.requestId));
      if (lane.gaps.join(',') == s.gaps.join(',')) lane.gaps = const [];
      if (!lane.unread) lane.toldSince = null;
    }
  });
}
