// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server says of the requests that wait in a business: for whom each one waits, whether whoever asked decides
// it alone, whether its rule asks for more people than there are, and what the reader can do. The server judges it again
// on every write; what is read here only says what a page may offer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/decision_waits.dart';

/// What the reader may know of one waiting request.
class RequestWaits {
  const RequestWaits({
    required this.eventId,
    this.alone = false,
    this.testSide = false,
    this.short = false,
    this.required = 1,
    this.able = 0,
    this.canWithdraw = false,
    this.away = false,
    this.waits = noDecisionWaits,
  });

  factory RequestWaits.fromJson(JsonReader row) => RequestWaits(
    eventId: row.string('event_id'),
    alone: row.boolOr('alone', fallback: false),
    testSide: row.boolOr('test_side', fallback: false),
    short: row.boolOr('short', fallback: false),
    required: row.intOrNull('required') ?? 1,
    able: row.intOrNull('able') ?? 0,
    canWithdraw: row.boolOr('can_withdraw', fallback: false),
    away: row.boolOr('away', fallback: false),
    waits: decisionWaitsOf(row),
  );

  final String eventId;

  /// Whoever asked is the owner and decides it alone: nobody else can, or they try it on the test side.
  final bool alone;

  /// It is [alone] on the test side; [waits] then names who would decide it on the live side, if anybody.
  final bool testSide;

  /// The rule asks for more than the people who can decide now can give.
  final bool short;

  /// How many people the rule asks for, and how many can decide now or have accepted already.
  final int required;
  final int able;

  /// The reader asked for it and can take it back here.
  final bool canWithdraw;

  /// It waits for the person it is about, who has an account but is not active at the moment.
  final bool away;

  /// Whose decision is missing: names where the reader may see the members, a number otherwise.
  final DecisionWaits waits;
}

/// The waiting requests of a business as the reader may know them.
class DecisionOverview {
  const DecisionOverview({this.requests = const {}, this.bills});

  factory DecisionOverview.fromJson(Object? raw) {
    final json = JsonReader.of(raw, context: 'decision_waits_v1');
    final bills = json.objectOrNull('bills');
    return DecisionOverview(
      requests: {
        for (final r in json.objects('requests', RequestWaits.fromJson)) r.eventId: r,
      },
      bills: bills == null ? null : decisionWaitsOf(bills),
    );
  }

  /// By the id of the request.
  final Map<String, RequestWaits> requests;

  /// Who else decides the bills, for a reader who decides them; null for everybody else.
  final DecisionWaits? bills;

  /// The requests only whoever asked can decide.
  Set<String> get alone => {
    for (final r in requests.values)
      if (r.alone) r.eventId,
  };
}
