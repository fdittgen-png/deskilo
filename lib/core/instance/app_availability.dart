// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- since when an app of a compatibility number is available on
// each channel this installation promises, and the first day the oldest app
// accepted may be raised to it (migration 1051). The server computes that day
// (`app_floor_raise_earliest`); the app shows it, and records the receipts
// the platform owner enters. The rules a receipt meets before it is sent are
// the server's, said again here so a field can say what is wrong.
import 'dart:convert';

import '../codes/dk_code.dart';
import '../data/server_error.dart';
import '../trace/trace_logger.dart';
import 'app_channel.dart';

/// One receipt: since when an app of [number] is available on a channel,
/// and what proves it. Never changed: a correction is a new receipt that
/// names the one it corrects ([correctsId]).
class AppAvailabilityReceipt {
  const AppAvailabilityReceipt({
    required this.id,
    required this.number,
    required this.channelWire,
    required this.since,
    required this.evidence,
    this.correctsId,
    this.recorded,
  });

  final String id;
  final int number;

  /// The server's word for the channel, kept as it came: a channel this app
  /// does not know is shown by that word, never as another channel.
  final String channelWire;
  final DateTime since;
  final String evidence;
  final String? correctsId;
  final DateTime? recorded;

  /// The channel, or null for one this app does not know.
  AppChannel? get channel => AppChannel.fromWire(channelWire);

  /// The receipt in [raw], or null when it lacks what a receipt is.
  static AppAvailabilityReceipt? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], channel = raw['channel'], evidence = raw['evidence'];
    final number = _int(raw['number']), since = _day(raw['since']);
    if (id is! String ||
        channel is! String ||
        number == null ||
        since == null) {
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
}

/// What `app_availability_v1()` answers: the channels promised, the support
/// window, the platform's day (UTC), every receipt, and per compatibility
/// number the first day the floor may be raised to it (null while a promised
/// channel has no receipt).
class AppAvailability {
  const AppAvailability({
    required this.promised,
    required this.windowDays,
    required this.today,
    required this.receipts,
    required this.earliest,
  });

  /// The promised channels by the server's word, unknown words kept.
  final List<String> promised;
  final int? windowDays;
  final DateTime today;
  final List<AppAvailabilityReceipt> receipts;
  final Map<int, DateTime?> earliest;

  /// The compatibility numbers with a receipt, newest first.
  List<int> get numbers =>
      ({for (final r in receipts) r.number}.toList()..sort((a, b) => b - a));

  /// The receipts of [number], in the server's order.
  List<AppAvailabilityReceipt> receiptsOf(int number) => [
    for (final r in receipts)
      if (r.number == number) r,
  ];

  /// The first day the floor may be raised to [number], or null.
  DateTime? earliestFor(int number) => earliest[number];

  /// The promised channels on which no app of [number] or newer has a
  /// receipt: what keeps [earliestFor] null.
  List<String> missingFor(int number) => [
    for (final channel in promised)
      if (!receipts.any((r) => r.channelWire == channel && r.number >= number))
        channel,
  ];

  /// The answer in [raw]; a receipt that cannot be read is left out, an
  /// answer without its day is refused.
  static AppAvailability fromJson(Object? raw) {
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
          for (final r in receipts) ?AppAvailabilityReceipt.fromJson(r),
      ],
      earliest: {
        if (earliest is Map)
          for (final MapEntry(:key, :value) in earliest.entries)
            ?int.tryParse('$key'): _day(value),
      },
    );
  }
}

/// A field of the receipt form, by the name the server's DKY03 detail gives.
enum AppReceiptField {
  number,
  channel,
  since,
  evidence,
  corrects;

  static AppReceiptField? fromWire(String? wire) {
    for (final field in values) {
      if (field.name == wire) return field;
    }
    return null;
  }
}

/// The longest evidence the server keeps.
const appReceiptEvidenceMax = 500;

/// A receipt about to be recorded.
class AppReceiptDraft {
  const AppReceiptDraft({
    required this.number,
    required this.channel,
    required this.since,
    required this.evidence,
    this.correctsId,
  });

  final int? number;
  final AppChannel? channel;
  final DateTime? since;
  final String evidence;
  final String? correctsId;
}

/// The fields of [draft] the server would refuse on [today] (the platform's
/// day); empty when it may be sent.
Set<AppReceiptField> appReceiptProblems(
  AppReceiptDraft draft, {
  required DateTime today,
}) {
  final since = draft.since;
  final evidence = draft.evidence.trim().length;
  return {
    if (draft.number == null || draft.number! < 1) AppReceiptField.number,
    if (draft.channel == null) AppReceiptField.channel,
    if (since == null || _dateOnly(since).isAfter(_dateOnly(today)))
      AppReceiptField.since,
    if (evidence < 1 || evidence > appReceiptEvidenceMax)
      AppReceiptField.evidence,
  };
}

/// What recording a receipt answers: its id, and the first day the floor
/// may now be raised to its number (null while a promised channel lacks one).
typedef AppReceiptRecorded = ({String receiptId, DateTime? earliest});

/// The field a refusal of a receipt names (DKY03), or null for any other
/// failure.
AppReceiptField? refusedReceiptField(Object error) {
  if (serverErrorCode(error) != DkCode.dky03) return null;
  final details = serverErrorDetails(error);
  if (details == null) return null;
  try {
    final decoded = jsonDecode(details);
    return decoded is Map
        ? AppReceiptField.fromWire('${decoded['field']}')
        : null;
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn(
      'instance',
      'a receipt refusal detail was not JSON',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

/// Reads and records the receipts; the platform owner's only (DKN01 for
/// anyone else).
abstract interface class AppAvailabilityRepository {
  Future<AppAvailability> read();

  Future<AppReceiptRecorded> record(AppReceiptDraft draft);
}

/// The platform owner's command over the receipts: a receipt is recorded,
/// never changed (a correction is a new one).
class AppAvailabilityCommands {
  const AppAvailabilityCommands(this._repository);

  final AppAvailabilityRepository _repository;

  /// Records [draft]; a DKY03 refusal names the field ([refusedReceiptField]).
  Future<AppReceiptRecorded> record(AppReceiptDraft draft) =>
      _repository.record(draft);
}

/// The day [d] names, without its time.
DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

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

/// [day] as the server writes a date.
String appReceiptDayWire(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
