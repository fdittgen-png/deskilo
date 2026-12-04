// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the Demo's French till journal, as 1072 keeps it: last month's front counter (opened, three sales, closed)
// and its day close, each entry chained on the one before in its stream (the server's hash, till_journal.dart) and
// signed with the Demo business's key (ECDSA P-256, as the signer does). A month or a year is closed once, after it
// ended; its archive holds the period's entries and verifies with the public key alone.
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
    _append('business', kind.entryKind, {'period': period, 'from': '$from', 'to': '$to'}, _today);
    return (await closes(workspaceId)).first;
  }

  @override
  Future<TillJournalArchiveData> archive(String workspaceId, String closeEntryId) async {
    final close = _rows.firstWhere((r) => r.id == closeEntryId);
    final body = JsonReader.of(jsonDecode(close.entry.body), context: 'demo_journal_close');
    final from = DateTime.parse(body.string('from'));
    final to = DateTime.parse(body.string('to'));
    final kept = [
      for (final r in _rows)
        if (r.id == close.id || (!r.at.isBefore(from) && r.at.isBefore(to) && r.entry.stream != 'business') ||
            (r.entry.stream == 'business' && !r.at.isBefore(from) && r.entry.position <= close.entry.position))
          r.entry,
    ];
    return TillJournalArchiveData(
      period: body.string('period'),
      entries: kept,
      publicKey: publicKey,
      startsAt: {
        for (final stream in {for (final e in kept) e.stream})
          if (kept.firstWhere((e) => e.stream == stream) case final first when first.position > 1)
            stream: (position: first.position - 1, hash: first.previousHash),
      },
    );
  }
}

/// The Demo's till journal: one book for the session, as of the Demo's [today].
List<Override> demoTillJournalOverrides(DateTime today) => [
  tillJournalPortProvider.overrideWithValue(DemoTillJournal(today)),
];
