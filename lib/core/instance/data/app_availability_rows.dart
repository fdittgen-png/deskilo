// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- what `app_availability_v1` and `record_app_availability_v1`
// answer (migration 1051), read where a server row is read. What a receipt
// lacks leaves it out; an answer without the platform's day is refused.
import 'dart:convert';

import '../app_availability.dart';

/// The answer of `app_availability_v1` in [raw]; a receipt that cannot be
/// read is left out, an answer without its day is refused.
AppAvailability appAvailabilityFromJson(Object? raw) {
  final map = raw is String ? jsonDecode(raw) : raw;
  if (map is! Map) {
    throw const FormatException('app availability: not an object');
  }
  final today = _day(map['today']);
  if (today == null) throw const FormatException('app availability: no day');
  final promised = map['promised'],
      receipts = map['receipts'],
      earliest = map['earliest'];
  return AppAvailability(
    promised: [
      if (promised is List)
        for (final p in promised)
          if (p is String) p,
    ],
    windowDays: _int(map['window_days']),
    today: today,
    receipts: [
      if (receipts is List)
        for (final r in receipts) ?_receiptFromJson(r),
    ],
    earliest: {
      if (earliest is Map)
        for (final MapEntry(:key, :value) in earliest.entries)
          ?int.tryParse('$key'): _day(value),
    },
  );
}

/// The receipt in [raw], or null when it lacks what a receipt is.
AppAvailabilityReceipt? _receiptFromJson(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'], channel = raw['channel'], evidence = raw['evidence'];
  final number = _int(raw['number']), since = _day(raw['since']);
  if (id is! String || channel is! String || number == null || since == null) {
    return null;
  }
  final corrects = raw['corrects'];
  return AppAvailabilityReceipt(
    id: id,
    number: number,
    channelWire: channel,
    since: since,
    evidence: evidence is String ? evidence : '',
    correctsId: corrects is String ? corrects : null,
    recorded: DateTime.tryParse('${raw['recorded']}'),
  );
}

/// What `record_app_availability_v1` answered in [answer].
AppReceiptRecorded appReceiptRecordedFromJson(Object? answer) {
  if (answer is! Map || answer['receipt_id'] is! String) {
    throw const FormatException('record_app_availability_v1: no receipt id');
  }
  return (
    receiptId: answer['receipt_id'] as String,
    earliest: _day(answer['earliest']),
  );
}

int? _int(Object? raw) => switch (raw) {
  final int n => n,
  final num n => n.toInt(),
  final String s => int.tryParse(s),
  _ => null,
};

/// A server date ('2026-12-01'), or null.
DateTime? _day(Object? raw) {
  if (raw is! String || raw.length < 10) return null;
  final parsed = DateTime.tryParse(raw.substring(0, 10));
  return parsed == null
      ? null
      : DateTime(parsed.year, parsed.month, parsed.day);
}
