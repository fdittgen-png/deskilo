// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fee of a class kept in memory, by the rules of the server: the sum over its teachers, confirmed before reckoned, and
// none as long as a part of it is not known.
import 'package:deskilo/features/sessions/data/in_memory_fee_books.dart';
import 'package:deskilo/features/sessions/data/in_memory_fee_lines.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/session_fee_rules.dart';
import 'package:deskilo/features/sessions/domain/session_fee_statements.dart';
import 'package:deskilo/features/sessions/domain/session_fee_worth.dart';
import 'package:flutter_test/flutter_test.dart';

/// The class 'c' of fifty minutes, as [teacher] gave it under [engagement].
GivenSession _given(String teacher, {String? engagement, GivenSessionState state = GivenSessionState.completed}) => GivenSession(
  id: 'c',
  practitionerId: teacher,
  engagementId: engagement ?? 'e-$teacher',
  serviceId: 'yoga',
  startsAt: DateTime(2026, 6, 10, 10),
  minutes: 50,
  state: state,
);

/// What the engagement of [teacher] pays from the first of June on.
SessionFeeRule _rule(String teacher, FeeBasis basis, {int minor = 0, int? share}) => SessionFeeRule(
  id: 'r-$teacher',
  engagementId: 'e-$teacher',
  practitionerId: teacher,
  basis: basis,
  amountMinor: minor,
  sharePoints: share,
  currency: 'GBP',
  validFrom: DateTime(2026, 6),
);

/// A business where Emil, Noor and Pia are sent by a supplier each, Quin is employed, and the class was worth 149.00.
FeeBooks _books(List<GivenSession> sessions, {List<FeeWorthGap> missing = const []}) => FeeBooks(
  currency: 'GBP',
  today: () => DateTime(2026, 7, 10),
  sessions: () => sessions,
  engagements: () => [
    for (final t in const ['emil', 'noor', 'pia'])
      PractitionerEngagement(id: 'e-$t', practitionerId: t, kind: EngagementKind.contractor, supplierId: 's-$t', validFrom: DateTime(2026)),
    PractitionerEngagement(id: 'e-quin', practitionerId: 'quin', kind: EngagementKind.employee, memberId: 'm', validFrom: DateTime(2026)),
  ],
  suppliers: () => const [],
  practitionerNames: const {},
  serviceNames: const {},
  bills: InMemoryFeeBills(),
  worthOf: (_) => (minor: 14900, missing: missing),
);

void main() {
  final rules = [_rule('emil', FeeBasis.share, share: 6000), _rule('noor', FeeBasis.hour, minor: 3000)];
  int? fee(List<GivenSession> given, {List<FeeWorthGap> missing = const []}) =>
      feeOfClass(_books(given, missing: missing), rules, const [], 'c')?.minor;

  test('60 % of 149.00 is 89.40, fifty minutes at 30.00 an hour are 25.00, and two teachers are one sum', () {
    expect(fee([_given('emil')]), 8940);
    expect(fee([_given('noor')]), 2500);
    expect(fee([_given('emil'), _given('noor')]), 11440);
  });

  test('somebody employed adds nothing, and alone has no fee', () {
    expect(fee([_given('emil'), _given('quin')]), 8940);
    expect(fee([_given('quin')]), isNull);
    expect(fee(const []), isNull);
  });

  test('as long as one of two is not known there is no fee', () {
    expect(fee([_given('noor'), _given('pia')]), isNull, reason: 'no amount is agreed');
    expect(fee([_given('noor'), _given('emil', engagement: 'nobody said')]), isNull);
    expect(fee([_given('emil', state: GivenSessionState.notClosed)]), isNull);
    expect(fee([_given('noor'), _given('emil')], missing: const [FeeWorthGap.toPay]), isNull);
  });

  test('called off, a class earns nothing', () => expect(fee([_given('emil', state: GivenSessionState.calledOff)]), 0));

  test('what was confirmed stays when the rate changes, and a correction counts once it is confirmed', () {
    final books = _books([_given('noor')]);
    KeptFeeStatement month(int m) => KeptFeeStatement(id: 'st-$m', supplierId: 's-noor', periodStart: DateTime(2026, m));
    final june = month(6), july = month(7);
    refreshFeeLines(books, rules, june, [june]);
    final dearer = [_rule('noor', FeeBasis.hour, minor: 9900)];
    int? now() => feeOfClass(books, dearer, [june, july], 'c')?.minor;
    expect(now(), 8250, reason: 'a proposal follows the rule');
    june.confirmed = true;
    expect(now(), 2500);
    july.lines.add(
      SessionFeeLine(id: 'k', kind: FeeLineKind.correction, feeMinor: 500, sessionId: 'c', practitionerId: 'noor', correctsLineId: june.lines.single.id),
    );
    expect(now(), 2500);
    july.confirmed = true;
    expect(now(), 3000);
  });
}
