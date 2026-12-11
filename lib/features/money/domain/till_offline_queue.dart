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
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../../../core/trace/trace_logger.dart';
import 'till_offline.dart';
import 'till_quantity.dart';

/// Where the device keeps the offline state: the app's encrypted store; a test keeps it in memory.
abstract interface class OfflineStore {
  Future<String?> read();
  Future<void> write(String json);

  /// #4960 -- writes [json] only when the store still holds [expected] (null: nothing), in one step; false when another writer
  /// of the same store (a second app instance) changed it since.
  Future<bool> writeIf(String? expected, String json);
  Future<void> wipe();
}

/// The sale could not be recorded: [refusal] says why (a typed basket is never lost: it stays in the till).
class OfflineRecordRefused implements TypedRefusal {
  const OfflineRecordRefused(this.refusal);

  final OfflineRefusal refusal;
}

/// The offline state on the device could not be read (a version this app does not know, or text that is not ours). Nothing is
/// written over it: the sales it may hold are not lost. [TillOfflineQueue.discardUnreadable] drops it, on someone's decision.
class OfflineStoreUnreadable implements TypedRefusal {
  const OfflineStoreUnreadable();
}

/// #4940 -- the device could not keep the state just made (a sale, a price list, a session): what was kept before stands, and the
/// same act can be tried again. A sale tried again under its attempt id is kept once, whether or not the failed write landed.
class OfflineStoreWriteFailed implements TypedRefusal {
  const OfflineStoreWriteFailed();
}

/// One line the till asks to ring up offline: an item and its exact quantity text.
class OfflineBasketLine {
  const OfflineBasketLine({required this.itemId, required this.quantity});

  final String itemId;
  final String quantity;
}

/// The sales and numbers of one till session on this device.
class _Lane {
  _Lane(this.sessionId);

  final String sessionId;
  int nextSeq = 1;
  DateTime? since;
  final List<OfflineSale> pending = [];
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
  final Map<String, _Lane> _lanes = {};
  final Map<String, OfflinePrice> _prices = {};
  bool _loaded = false;

  // #4940 -- the state as the store last held it for certain; a write that fails is undone back to it. Null: nothing stored yet.
  String? _committed;
  // a write failed and the store could not be read back: what it holds is unknown until it is read again
  bool _uncertain = false;
  Future<void> _turn = Future<void>.value();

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

  _Lane? get _lane => _current == null ? null : _lanes[_current];

  Future<void> load() async {
    if (_loaded && !_uncertain) return;
    if (_uncertain) _forget();
    final raw = await store.read();
    _committed = raw;
    _uncertain = false;
    if (raw != null) {
      try {
        _read(jsonDecode(raw));
      } on Object {
        // not ours, or not a version we know: whatever it holds stays where it is
        _forget();
        throw const OfflineStoreUnreadable();
      }
    }
    _deviceId ??= newRequestId();
    _loaded = true;
    for (final lane in _lanes.values) {
      // sales made before devices named themselves are this device's now: one name for every number of a session
      for (var i = 0; i < lane.pending.length; i++) {
        if (lane.pending[i].deviceId == null) lane.pending[i] = lane.pending[i].madeBy(_deviceId!);
      }
    }
  }

  void _read(Object? json) {
    final r = JsonReader.of(json, context: 'offline.state');
    final version = r.integer('v');
    if (version != 1 && version != _version) throw const FormatException('offline state version');
    for (final p in r.listOrAbsent('prices')) {
      final price = OfflinePrice.fromJson(p);
      _prices[price.itemId] = price;
    }
    if (version == 1) {
      // one session, as the first release kept it
      final id = r.stringOrNull('session_id');
      if (id != null) _readLane(id, r);
      _current = id;
      return;
    }
    _deviceId = r.stringOrNull('device_id');
    for (final l in r.listOrAbsent('lanes')) {
      final lane = JsonReader.of(l, context: 'offline.lane');
      _readLane(lane.string('session_id'), lane);
    }
    _current = r.stringOrNull('current');
  }

  void _readLane(String id, JsonReader j) {
    final since = j.stringOrNull('offline_since');
    final lane = _Lane(id)
      ..nextSeq = j.intOrNull('next_seq') ?? 1
      ..since = since == null ? null : DateTime.parse(since).toUtc();
    for (final s in j.listOrAbsent('sales')) {
      lane.pending.add(OfflineSale.fromJson(s));
    }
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
  Future<void> _save(void Function() apply) {
    // one change at a time in this instance: each is made on what the one before it kept
    final turn = _turn.then((_) => _saveNow(apply));
    _turn = turn.then<void>((_) {}, onError: (Object _, StackTrace _) {});   // a failed change does not stop the next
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
        },
    ],
  });

  /// Drops what the device holds when it could not be read: the one way past [OfflineStoreUnreadable], taken on someone's decision.
  Future<void> discardUnreadable() async {
    await store.wipe();
    _forget();
    _committed = null;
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
      _lanes.putIfAbsent(sessionId, () => _Lane(sessionId)).since ??= now.toUtc();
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
    final lines = price(basket)!;
    final total = lines.fold<int>(0, (a, l) => a + l.amountMinor);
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

  /// Sends what waits, session by session and in order, [_batch] at a time. A connection that fails throws and leaves what was not
  /// answered where it was (the same request ids go again); once the server has answered a sale, accepted or refused, it leaves the
  /// device. A session the server refuses as a whole (it was closed) keeps its sales and does not hold the others back; its error is
  /// thrown when every session has been tried. Returns the answers, or null when there was nothing to send.
  Future<OfflineSyncAnswer?> sync(TillOfflinePort port, {required String workspaceId, required int minorDigits}) async {
    await load();
    final tally = _SyncTally();
    var sent = false;
    Object? failure;
    StackTrace? failureTrace;
    try {
      for (final lane in _lanes.values.where((l) => l.pending.isNotEmpty && l.since != null).toList()) {
        sent = true;
        try {
          await _syncLane(lane, port, workspaceId, minorDigits, tally);
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'the offline sales of a session could not be sent', error: e, stackTrace: st);
          failure ??= e;
          failureTrace ??= st;
        }
      }
    } finally {
      // what the server answered has left the device even when a later batch failed; the rest goes again under its request ids
      await _save(() {
        for (final lane in _lanes.values) {
          lane.pending.removeWhere((s) => tally.answered.contains(s.requestId));
          if (lane.pending.isEmpty) lane.since = null;
        }
      });
    }
    if (failure != null) Error.throwWithStackTrace(failure, failureTrace!);
    return sent ? OfflineSyncAnswer(results: tally.results, gaps: tally.gaps.toList()..sort()) : null;
  }

  Future<void> _syncLane(_Lane lane, TillOfflinePort port, String workspaceId, int minorDigits, _SyncTally tally) async {
    while (lane.pending.isNotEmpty) {
      final batch = lane.pending.take(_batch).toList();
      final answer = await port.sync(workspaceId, sessionId: lane.sessionId, offlineSince: lane.since!, sales: batch, minorDigits: minorDigits);
      final answered = {for (final r in answer.results) r.requestId};
      if (answered.isEmpty) break;
      lane.pending.removeWhere((s) => answered.contains(s.requestId));
      tally.answered.addAll(answered);
      tally.results.addAll(answer.results);
      tally.gaps
        ..clear()
        ..addAll(answer.gaps);
    }
  }
}

/// What a send collected: the server's answers, the request ids it answered, and the gaps it saw.
class _SyncTally {
  final results = <OfflineSaleResult>[];
  final answered = <String>{};
  final gaps = <int>{};
}
