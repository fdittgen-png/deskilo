// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- a server for the sales a till made offline, in memory, with the rules of `counter_offline_sync_v1`. The cases of
// test/fixtures/offline_sync_cases.json run on it and on the real function, so it cannot answer what the server would not.
// The connection can be cut before a call arrives or after the server kept it: the second is the one that loses only the answer.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Where a call is cut.
enum OfflineCut {
  /// The call never reaches the server.
  before,

  /// The server keeps the sales; its answer is lost.
  after,
}

/// A sale as the server holds it: the request id is its name for good, whatever the answer was.
class ServerSale {
  const ServerSale({
    required this.sessionId,
    required this.device,
    required this.digest,
    required this.totalMinor,
    required this.sold,
    required this.result,
  });

  final String sessionId;
  final String device;

  /// Everything the sale says: another sale under its id does not say the same.
  final String digest;
  final int totalMinor;

  /// How much of each item it sold, in thousandths.
  final Map<String, int> sold;
  final OfflineSaleResult result;
}

class OfflineSyncServer implements TillOfflinePort {
  OfflineSyncServer({required Map<String, int> prices}) : prices = {...prices};

  /// The items on sale and their price now; an item taken out is not sold any more.
  final Map<String, int> prices;

  /// The open sessions, and those closed since.
  final Map<String, bool> _open = {};

  /// Every sale received, accepted or refused, under its request id.
  final Map<String, ServerSale> sales = {};

  /// The cut of each next call, in order; null for a call that goes through. Empty: every call goes through.
  final List<OfflineCut?> cuts = [];

  /// Runs once the server has kept a call and before it answers: what somebody else does in the middle of a send.
  Future<void> Function(int call)? onKept;

  int calls = 0;
  int _numbers = 0;

  void open(String sessionId) => _open[sessionId] = true;
  void close(String sessionId) => _open[sessionId] = false;
  bool isOpen(String sessionId) => _open[sessionId] ?? false;

  Iterable<ServerSale> get accepted => sales.values.where((s) => s.result.accepted);
  int get receipts => accepted.length;
  int get cashMinor => accepted.fold(0, (a, s) => a + s.totalMinor);

  /// What was sold of each item, in thousandths: what the stock went down by.
  Map<String, int> get sold {
    final out = <String, int>{};
    for (final s in accepted) {
      s.sold.forEach((item, n) => out[item] = (out[item] ?? 0) + n);
    }
    return out;
  }

  @override
  Future<OfflineSyncAnswer> sync(
    String workspaceId, {
    required String sessionId,
    required DateTime offlineSince,
    required List<OfflineSale> sales,
    required int minorDigits,
  }) async {
    final call = ++calls;
    // a call takes its turn on the event loop, as one over a network does: another writer can act in between
    await Future<void>.delayed(Duration.zero);
    final cut = cuts.isEmpty ? null : cuts.removeAt(0);
    if (cut == OfflineCut.before) throw StateError('no connection');
    final answer = _take(sessionId, sales, minorDigits);
    await onKept?.call(call);
    if (cut == OfflineCut.after) throw StateError('the answer was lost');
    return answer;
  }

  /// Takes all of [sent] or none of it: a refusal of the call leaves nothing behind.
  OfflineSyncAnswer _take(String sessionId, List<OfflineSale> sent, int minorDigits) {
    final fresh = <String, ServerSale>{};
    final results = <OfflineSaleResult>[];
    final devices = <String>{};
    for (final s in sent) {
      final device = s.deviceId ?? '';
      devices.add(device);
      final digest = '$sessionId|${jsonEncode(s.toSyncJson(minorDigits: minorDigits))}';
      final known = sales[s.requestId] ?? fresh[s.requestId] ?? _at(sessionId, device, s.seq, fresh);
      if (known != null) {
        if (known.result.requestId != s.requestId || known.digest != digest) {
          throw const PostgrestException(message: 'this request id or sequence number already holds another sale', code: DkCode.dkl16);
        }
        results.add(_answer(s, accepted: known.result.accepted, reason: known.result.reason, number: known.result.number, replayed: true));
        continue;
      }
      if (!isOpen(sessionId)) throw const PostgrestException(message: 'open the till first', code: DkCode.dkl12);
      final reason = _refusal(s);
      final result = _answer(s, accepted: reason.isEmpty, reason: reason, number: reason.isEmpty ? 'R-${++_numbers}' : '', replayed: false);
      results.add(result);
      fresh[s.requestId] = ServerSale(
        sessionId: sessionId,
        device: device,
        digest: digest,
        totalMinor: s.totalMinor,
        sold: soldBy(s),
        result: result,
      );
    }
    sales.addAll(fresh);
    return OfflineSyncAnswer(results: results, gaps: _gaps(sessionId, devices));
  }

  /// Why one sale is refused while the others are kept; empty when it is accepted.
  String _refusal(OfflineSale s) {
    for (final l in s.lines) {
      final price = prices[l.itemId];
      if (price == null) return OfflineSaleReason.item.wire;
      if (price != l.unitMinor) return OfflineSaleReason.price.wire;
    }
    return s.changeMinor == s.cashGivenMinor - s.totalMinor ? '' : OfflineSaleReason.cash.wire;
  }

  ServerSale? _at(String sessionId, String device, int seq, Map<String, ServerSale> fresh) {
    for (final s in sales.values.followedBy(fresh.values)) {
      if (s.sessionId == sessionId && s.device == device && s.result.seq == seq) return s;
    }
    return null;
  }

  /// The numbers missing below the highest one received, of the devices that sent.
  List<int> _gaps(String sessionId, Set<String> devices) {
    final missing = <int>{};
    for (final d in devices) {
      final held = {
        for (final s in sales.values)
          if (s.sessionId == sessionId && s.device == d) s.result.seq,
      };
      final top = held.fold(0, (a, n) => n > a ? n : a);
      missing.addAll([for (var n = 1; n < top; n++) if (!held.contains(n)) n]);
    }
    return missing.toList()..sort();
  }

  static OfflineSaleResult _answer(OfflineSale s, {required bool accepted, required String reason, required String number, required bool replayed}) =>
      OfflineSaleResult(seq: s.seq, requestId: s.requestId, accepted: accepted, reason: reason, number: number, replayed: replayed);

  /// What [s] sells of each item, in thousandths.
  static Map<String, int> soldBy(OfflineSale s) {
    final out = <String, int>{};
    for (final l in s.lines) {
      out[l.itemId] = (out[l.itemId] ?? 0) + (double.parse(l.quantity) * 1000).round();
    }
    return out;
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => const OfflineList(sales: [], gaps: []);
}
