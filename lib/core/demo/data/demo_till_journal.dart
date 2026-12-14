// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the Demo's French till journal, as 1072 and 1187 keep it: last month's front counter (opened, three sales, closed)
// and its day close, each entry chained on the one before in its stream (the server's hash, till_journal.dart) and
// signed with the Demo business's key (ECDSA P-256, as the signer does). A month or a year is closed once, after it
// ended, freezing each stream's bounds and the period's totals; its archive holds the period's entries, the business
// stream on to the close as proof, and verifies with the public key alone, as fiscal evidence too.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/features/money/providers/till_journal_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:pointycastle/export.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';

/// The Demo business's signing key: a fixed scalar, so the Demo's signatures are the same every session.
final BigInt _demoKey = BigInt.parse('6c0d1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5', radix: 16);

@visibleForTesting
class DemoTillJournal implements TillJournalPort {
  DemoTillJournal(this._today) {
    final day = DateTime(_today.year, _today.month - 1, 15, 9);
    const till = 'till:demo-till-front';
    _append(till, TillJournalKind.tillOpened, {'float_minor': 15000}, day);
    for (final (i, total) in [450, 1290, 380].indexed) {
      _append(till, TillJournalKind.receipt, {'number': 'T1-${1001 + i}', 'total_minor': total, 'currency': 'EUR'},
          day.add(Duration(hours: 1 + i)));
    }
    _append(till, TillJournalKind.tillClosed, {'counted_minor': 17120}, day.add(const Duration(hours: 9)));
    _append('business', TillJournalKind.dayClose, {'business_date': '${day.year}-${_two(day.month)}-15'},
        day.add(const Duration(hours: 10)));
  }

  final DateTime _today;
  final List<({TillJournalEntry entry, DateTime at, String id})> _rows = [];

  /// The Demo business's one key, as the server lists it.
  static const String _keyId = 'demo-journal-key';

  static TillJournalKey get _key =>
      TillJournalKey(id: _keyId, version: 1, publicKey: publicKey, fingerprint: tillJournalKeyFingerprint(publicKey));

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// The public key the Demo's signatures hold with: the uncompressed point, base64.
  static String get publicKey {
    final params = ECCurve_secp256r1();
    return base64.encode((params.G * _demoKey)!.getEncoded(false));
  }

  void _append(String stream, TillJournalKind kind, Map<String, Object?> body, DateTime at) {
    final last = _rows.where((r) => r.entry.stream == stream).lastOrNull?.entry;
    final position = (last?.position ?? 0) + 1;
    final previous = last?.hash ?? tillJournalGenesis;
    final text = jsonEncode(body);
    final hash = tillJournalHash(position: position, previousHash: previous, kind: kind.wire, body: text);
    _rows.add((
      entry: TillJournalEntry(
        stream: stream,
        position: position,
        kind: kind.wire,
        body: text,
        previousHash: previous,
        hash: hash,
        signature: _sign(hash),
        signatureAlgo: 1,
        keyId: _keyId,
      ),
      at: at,
      id: 'demo-journal-${_rows.length + 1}',
    ));
  }

  /// ECDSA P-256 over the hash's UTF-8 bytes, r and s as 64 bytes, base64: the signer's form.
  static String _sign(String hash) {
    final params = ECCurve_secp256r1();
    final random = FortunaRandom()..seed(KeyParameter(Uint8List.fromList(utf8.encode(hash.substring(0, 32)))));
    final signer = ECDSASigner(SHA256Digest())
      ..init(true, ParametersWithRandom(PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(_demoKey, params)), random));
    final s = signer.generateSignature(Uint8List.fromList(utf8.encode(hash))) as ECSignature;
    return base64.encode([..._bytes32(s.r), ..._bytes32(s.s)]);
  }

  static List<int> _bytes32(BigInt n) =>
      List<int>.generate(32, (i) => ((n >> (8 * (31 - i))) & BigInt.from(0xff)).toInt());

  @override
  Future<List<TillPeriodClose>> closes(String workspaceId) async => [
    for (final r in _rows.reversed)
      if (TillPeriodKind.ofEntry(r.entry.kind) case final kind?)
        TillPeriodClose(
          entryId: r.id,
          kind: kind,
          period: JsonReader.of(jsonDecode(r.entry.body), context: 'demo_journal_close').string('period'),
          position: r.entry.position,
          hash: r.entry.hash,
          signed: true,
        ),
  ];

  @override
  Future<TillPeriodClose> closePeriod(
    String workspaceId, {
    required String requestId,
    required TillPeriodKind kind,
    required String period,
  }) async {
    final from = kind == TillPeriodKind.month ? DateTime.parse('$period-01') : DateTime(int.parse(period));
    final to = kind == TillPeriodKind.month ? DateTime(from.year, from.month + 1) : DateTime(from.year + 1);
    if (to.isAfter(_today)) {
      throw const PostgrestException(message: 'refused', code: DkCode.dkl14, details: '{"reason": "future"}');
    }
    // closed twice is closed once
    final first = (await closes(workspaceId)).where((c) => c.kind == kind && c.period == period).firstOrNull;
    if (first != null) return first;
    // the close freezes each stream's bounds and the period's totals, as counter_period_close_v1 does
    final streams = _bounds(from, to);
    _append('business', kind.entryKind, {
      'period': period,
      'from': '$from',
      'to': '$to',
      'streams': {for (final MapEntry(:key, :value) in streams.entries) key: value.toJson()},
      'period_totals': _totals(streams),
    }, _today);
    return (await closes(workspaceId)).first;
  }

  /// Per stream with an entry before [to]: the last entry before [from] and the last before [to].
  Map<String, TillJournalBounds> _bounds(DateTime from, DateTime to) {
    TillJournalPoint lastBefore(String stream, DateTime at) {
      final e = _rows.where((r) => r.entry.stream == stream && r.at.isBefore(at)).lastOrNull?.entry;
      return (position: e?.position ?? 0, hash: e?.hash ?? tillJournalGenesis);
    }

    return {
      for (final stream in {for (final r in _rows) if (r.at.isBefore(to)) r.entry.stream})
        stream: TillJournalBounds(start: lastBefore(stream, from), end: lastBefore(stream, to)),
    };
  }

  List<Map<String, Object?>> _totals(Map<String, TillJournalBounds> streams) {
    final by = <String, ({int sales, int receipts})>{};
    for (final r in _rows) {
      final b = streams[r.entry.stream];
      if (b == null || r.entry.position <= b.start.position || r.entry.position > b.end.position) continue;
      if (r.entry.kind != TillJournalKind.receipt.wire) continue;
      final body = JsonReader.of(jsonDecode(r.entry.body), context: 'demo_journal_receipt');
      final was = by[body.string('currency')] ?? (sales: 0, receipts: 0);
      by[body.string('currency')] = (sales: was.sales + body.integer('total_minor'), receipts: was.receipts + 1);
    }
    return [
      for (final c in by.keys.toList()..sort())
        {'currency': c, 'sales_minor': by[c]!.sales, 'corrections_minor': 0, 'receipts': by[c]!.receipts},
    ];
  }

  @override
  Future<TillJournalArchiveData> archive(String workspaceId, String closeEntryId) async {
    final close = _rows.firstWhere((r) => r.id == closeEntryId);
    final body = JsonReader.of(jsonDecode(close.entry.body), context: 'demo_journal_close');
    final streams = tillJournalBoundsOf(body.objectOrEmpty('streams'));
    final closeEnd = streams[close.entry.stream]?.end.position ?? 0;
    final kept = <TillJournalEntry>[];
    for (final stream in {for (final r in _rows) r.entry.stream}.toList()..sort()) {
      for (final r in _rows.where((r) => r.entry.stream == stream)) {
        final e = r.entry;
        final b = streams[stream];
        final inPeriod = b != null && e.position > b.start.position && e.position <= b.end.position;
        final onToClose = stream == close.entry.stream && e.position > closeEnd && e.position <= close.entry.position;
        if (!inPeriod && !onToClose) continue;
        kept.add(onToClose && r.id != close.id
            ? TillJournalEntry(stream: e.stream, position: e.position, kind: e.kind, body: e.body,
                previousHash: e.previousHash, hash: e.hash, signature: e.signature, signatureAlgo: e.signatureAlgo,
                keyId: e.keyId, proof: true)
            : e);
      }
    }
    return TillJournalArchiveData(
      period: body.string('period'),
      entries: kept,
      publicKey: publicKey,
      keys: [_key],
      kind: close.entry.kind,
      close: TillJournalCloseRef(stream: close.entry.stream, position: close.entry.position, hash: close.entry.hash),
      streams: streams,
      statesBounds: true,
      startsAt: {
        for (final MapEntry(:key, :value) in streams.entries)
          if (value.start.position > 0 && (value.count > 0 || key == close.entry.stream)) key: value.start,
      },
    );
  }

  @override
  Future<Set<String>> keyFingerprints(String workspaceId) async => {_key.fingerprint};
}

/// The Demo's till journal: one book for the session, as of the Demo's [today].
List<Override> demoTillJournalOverrides(DateTime today) => [
  tillJournalPortProvider.overrideWithValue(DemoTillJournal(today)),
];
