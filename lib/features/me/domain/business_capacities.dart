// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What each business of my personal home knows of me, as my_business_capacities_v1 answers it: every business once, with
// every capacity it holds for me, its days, and the parts of my profile that reach it. The decoding is strict: an answer
// of another shape is an error, never an empty list. A word this build does not know (a newer server's) stays in the
// list as "unknown", so nothing a business holds goes missing.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'visibility.dart';

/// In what way a business knows a person.
enum BusinessCapacityKind {
  /// A membership of the business.
  member('member'),

  /// A request to join it, waiting or refused: no membership.
  request('request'),

  /// Somebody who gives sessions there; one capacity for each engagement.
  practitioner('practitioner'),

  /// Reading the invoices the business makes out to one of its customers.
  billing('billing'),

  /// A guest of its classes, tied to my account by the business's own record.
  guest('guest'),

  /// A capacity of a newer server.
  unknown('');

  const BusinessCapacityKind(this.wire);

  final String wire;

  /// The kind the server's word [wire] names.
  static BusinessCapacityKind of(String wire) =>
      values.where((k) => k != unknown && k.wire == wire).firstOrNull ??
      unknown;
}

/// Where a capacity stands today, on the business's own clock.
enum BusinessCapacityState {
  /// It holds today.
  holds('holds'),

  /// It begins on a day still to come.
  ahead('ahead'),

  /// It is over.
  ended('ended'),

  /// A state of a newer server: said with its days only.
  unknown('');

  const BusinessCapacityState(this.wire);

  final String wire;

  /// The state the server's word [wire] names.
  static BusinessCapacityState of(String wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ??
      unknown;
}

/// One capacity in which a business knows me.
class BusinessCapacity {
  const BusinessCapacity(this.kind, this.state, {this.since, this.until});

  /// One capacity of the server's answer.
  factory BusinessCapacity.fromJson(JsonReader r) => BusinessCapacity(
    BusinessCapacityKind.of(r.string('kind')),
    BusinessCapacityState.of(r.string('state')),
    since: _day(r, 'since'),
    until: _day(r, 'until'),
  );

  final BusinessCapacityKind kind;
  final BusinessCapacityState state;

  /// Its first day, and the day it ended or ends: calendar days of the business; null where it keeps none.
  final DateTime? since, until;
}

/// A calendar day of the answer, without an hour.
DateTime? _day(JsonReader r, String key) {
  final day = r.dateTimeOrNull(key);
  return day == null ? null : DateTime(day.year, day.month, day.day);
}

/// One business that knows me.
class KnowingBusiness {
  const KnowingBusiness({
    required this.workspaceId,
    required this.capacities,
    this.name,
    this.testSide = false,
    this.parts = const [],
  });

  /// One business of the server's answer.
  factory KnowingBusiness.fromJson(JsonReader r) => KnowingBusiness(
    workspaceId: r.string('workspace_id'),
    name: r.stringOrNull('name'),
    testSide: r.isTrue('test_side'),
    capacities: _rows(r, 'capacities', BusinessCapacity.fromJson),
    parts: [
      for (final part in r.requiredList('parts'))
        VisibilityField.fromWire(part is String ? part : null),
    ],
  );

  final String workspaceId;

  /// The business's name; null where it has none to show.
  final String? name;

  /// Whether this is the test side of a business.
  final bool testSide;
  final List<BusinessCapacity> capacities;

  /// The parts of my profile that reach the business; null for a part this build has no name for.
  final List<VisibilityField?> parts;
}

/// The businesses of the answer [raw], in the server's order.
List<KnowingBusiness> knowingBusinessesOf(Object? raw) => _rows(
  JsonReader.of(raw, context: 'my businesses'),
  'businesses',
  KnowingBusiness.fromJson,
);

/// The rows of the list [key], which the answer must carry: without it nothing is known, which is not "none".
List<T> _rows<T>(JsonReader r, String key, T Function(JsonReader row) decode) => [
  for (final row in r.requiredList(key))
    decode(JsonReader.of(row, context: r.context)),
];
