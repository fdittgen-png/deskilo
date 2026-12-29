// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two records of one person or company that are joined into one: what the server says before it, the joining and taking it
// back. The records are kept by members and customers together, so the values and the port stand here.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../codes/dk_code.dart';
import '../failure/app_failure.dart';

/// The kinds of rows that move with a joining and that this app has words for, as the server names them.
const recordJoinKinds = {
  'bookings', 'courses', 'passes', 'subscriptions', 'places', 'drafts', 'quote_drafts', 'order_drafts', 'contacts', 'addresses',
  'item_codes', 'vat_numbers', 'remote_links', 'remote_invitations',
};

/// What a joining would do, or did: [moves] by kind, and what stays with the record that goes. [invoices] is null where the
/// reader does not see them. [takes] names the numbers the record that stays has none of and takes over, [apart] those that stay
/// with the record that goes, because an account fills its own profile; an older server names neither.
class RecordJoinEffect {
  const RecordJoinEffect({
    required this.moves,
    required this.invoices,
    required this.pastClasses,
    this.takes = const [],
    this.apart = const [],
  });

  /// Reads the parts `moves`, `stay`, `takes` and `apart` of an answer.
  factory RecordJoinEffect.fromJson(JsonReader json) {
    final stay = json.objectOrAbsent('stay');
    return RecordJoinEffect(
      moves: _counts(json.objectOrEmpty('moves')),
      invoices: stay.intOrNull('invoices'),
      pastClasses: stay.intOrAbsent('past_classes') ?? 0,
      takes: json.strings('takes'),
      apart: json.strings('apart'),
    );
  }

  final Map<String, int> moves;
  final int? invoices;
  final int pastClasses;
  final List<String> takes;
  final List<String> apart;
}

/// One of the two ways round: the reasons against it, what it would do, the open amounts of the record that goes by currency
/// (null = not shown to the reader) and the [revision] that is sent with the joining.
class RecordJoinWay {
  const RecordJoinWay({required this.refused, required this.effect, required this.open, required this.revision});

  /// Reads `one_stays` or `other_stays`. The same record twice is answered without a revision.
  factory RecordJoinWay.fromJson(JsonReader json) => RecordJoinWay(
    refused: json.strings('refused'),
    effect: RecordJoinEffect.fromJson(json),
    open: json.raw('open') == null ? null : _counts(json.objectOrEmpty('open')),
    revision: json.stringOrNull('revision') ?? '',
  );

  final List<String> refused;
  final RecordJoinEffect effect;
  final Map<String, int>? open;
  final String revision;
}

/// Both records before a joining: their numbers, each field where they differ, the fields the reader does not read, and the
/// two ways round.
class RecordJoinPreview {
  const RecordJoinPreview({
    required this.one,
    required this.other,
    required this.numbers,
    required this.differs,
    required this.notShown,
    required this.oneStays,
    required this.otherStays,
  });

  /// Reads the answer of `records_join_preview_v1`.
  factory RecordJoinPreview.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'records_join_preview_v1');
    JsonReader part(Object? value) => JsonReader.of(value, context: 'records_join_preview_v1');
    return RecordJoinPreview(
      one: json.string('one'),
      other: json.string('other'),
      numbers: {
        for (final MapEntry(:key, :value) in json.objectOrEmpty('numbers').entries)
          if (value != null) key: '$value',
      },
      differs: {
        for (final MapEntry(:key, :value) in json.objectOrEmpty('differs').entries)
          key: (one: part(value).stringOr('one'), other: part(value).stringOr('other')),
      },
      notShown: json.strings('not_shown'),
      oneStays: RecordJoinWay.fromJson(part(json.raw('one_stays'))),
      otherStays: RecordJoinWay.fromJson(part(json.raw('other_stays'))),
    );
  }

  final String one;
  final String other;
  final Map<String, String> numbers;
  final Map<String, ({String one, String other})> differs;
  final List<String> notShown;
  final RecordJoinWay oneStays;
  final RecordJoinWay otherStays;

  /// The way round in which [id] stays.
  RecordJoinWay staying(String id) => id == one ? oneStays : otherStays;

  /// The record that goes when [id] stays.
  String going(String id) => id == one ? other : one;

  /// Who stays before anybody chose: the way that is not refused, else the record with the older number.
  String get preselected {
    if (oneStays.refused.isEmpty != otherStays.refused.isEmpty) return oneStays.refused.isEmpty ? one : other;
    final (a, b) = (numbers[one], numbers[other]);
    if (a == null || b == null) return a == null && b != null ? other : one;
    final (x, y) = (int.tryParse(a), int.tryParse(b));
    return (x != null && y != null ? x.compareTo(y) : a.compareTo(b)) <= 0 ? one : other;
  }
}

/// A joining that was done: its [id], the two records and what moved.
class RecordJoined {
  const RecordJoined({required this.id, required this.stays, required this.goes, required this.effect});

  /// Reads the answer of `records_join_v1`.
  factory RecordJoined.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'records_join_v1');
    return RecordJoined(
      id: json.string('id'),
      stays: json.string('stays'),
      goes: json.string('goes'),
      effect: RecordJoinEffect.fromJson(json),
    );
  }

  final String id;
  final String stays;
  final String goes;
  final RecordJoinEffect effect;
}

/// A joining that holds: [goes], the record with the [number], went into [stays], done by the member [by] at the moment [at].
/// The number is empty where the reader does not see that record.
typedef RecordJoining = ({String id, String stays, String goes, String number, String? by, DateTime at});

/// The refusal of a joining as the server words it, for [reasons].
Refusal recordJoinRefused(List<String> reasons) =>
    Refusal(code: DkCode.dku22, details: jsonEncode({'reasons': reasons}));

/// The refusal of a joining whose records changed since they were read.
Refusal recordJoinStale() => const Refusal(code: DkCode.dku23);

/// The refusal of a separation after something that moved was [used].
Refusal recordJoinUsed(List<String> used) => Refusal(code: DkCode.dku24, details: jsonEncode({'used': used}));

/// Reads what [error] says about a joining: the reasons against it, that a record changed since it was read (stale: the
/// preview is read again), or the tables of what was used since it moved, `separated` among them. Null for a failure that is
/// no answer to it. A reason is kept as it came, also one
/// this app does not know, and lists the server left out are empty: the page then speaks in general words.
({List<String> reasons, bool stale, List<String> used})? recordJoinRefusalOf(Object error) {
  if (error is! Refusal) return null;
  List<String> named(String key) {
    final list = RegExp('"$key"\\s*:\\s*\\[([^\\]]*)\\]').firstMatch(error.details ?? '')?[1] ?? '';
    return [for (final name in RegExp('"([a-z_]+)"').allMatches(list)) name[1]!];
  }

  return switch (error.code) {
    DkCode.dku22 => (reasons: named('reasons'), stale: false, used: const []),
    DkCode.dku23 => (reasons: const [], stale: true, used: const []),
    DkCode.dku24 => (reasons: const [], stale: false, used: named('used')),
    _ => null,
  };
}

/// Joining two records of one business and taking it back. The request id of a write is the same for every retry of it.
abstract interface class RecordJoinings {
  /// Both records side by side and the two ways round.
  Future<RecordJoinPreview> preview(String workspaceId, {required String one, required String other});

  /// Joins [goes] into [stays] as it was read with [revision].
  Future<RecordJoined> join(
    String workspaceId, {
    required String stays,
    required String goes,
    required String revision,
    required String requestId,
  });

  /// Takes the joining [joiningId] back.
  Future<void> separate(String workspaceId, {required String joiningId, required String requestId});

  /// The joinings that hold, the newest first.
  Future<List<RecordJoining>> open(String workspaceId);

  /// Each joined record with the one it went into, for whoever reads the members.
  Future<Map<String, String>> joinedInto(String workspaceId);
}

/// The numbers of [json] by their key.
Map<String, int> _counts(Map<String, Object?> json) => {
  for (final MapEntry(:key, :value) in json.entries)
    if (value is num) key: value.toInt(),
};
