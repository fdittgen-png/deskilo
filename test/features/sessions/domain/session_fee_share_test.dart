// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A fee that is a share of what a class was worth: the arithmetic with the numbers of the server's own test, the percentage a
// person types, and what the app reads of the server's answers.
import 'package:deskilo/features/sessions/domain/session_fee_changes.dart';
import 'package:deskilo/features/sessions/domain/session_fee_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_fee_rules.dart';
import 'package:deskilo/features/sessions/domain/session_fee_statements.dart';
import 'package:deskilo/features/sessions/domain/session_fee_worth.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line by share as it stands on a proposal.
SessionFeeLine _line({int share = 6000, int worth = 14900, int fee = 8940, List<FeeWorthGap> missing = const []}) =>
    SessionFeeLine(
      id: 'l',
      kind: FeeLineKind.session,
      basis: FeeBasis.share,
      rateMinor: 0,
      sharePoints: share,
      worthMinor: worth,
      worthMissing: missing,
      feeMinor: fee,
    );

/// A proposed statement with the one line [line].
SessionFeeStatement _with(SessionFeeLine line) => SessionFeeStatement(
  id: 's',
  supplierId: 'sup',
  supplierName: 'Emil',
  periodStart: DateTime(2026, 5),
  periodEnd: DateTime(2026, 6),
  currency: 'EUR',
  confirmed: false,
  revision: 1,
  lines: [line],
  totalMinor: line.feeMinor,
);

void main() {
  test('a share is rounded once, half a unit up, and never below zero', () {
    for (final (worth, share, fee) in const [
      (14900, 6000, 8940),
      (1, 5000, 1),
      (1, 4999, 0),
      (14900, 3333, 4966),
      (10000, 3333, 3333),
      (14900, 0, 0),
      (14900, 10000, 14900),
      (-500, 6000, 0),
    ]) {
      expect(feeShareOf(worth, share), fee, reason: '$share of $worth');
    }
  });

  test('a percentage has up to two decimals, parted by a point or a comma', () {
    for (final (typed, points) in const [
      ('60', 6000),
      ('33,33', 3333),
      ('33.33', 3333),
      (' 12,5 ', 1250),
      ('0', 0),
      ('100', 10000),
      ('100,01', null),
      ('33,333', null),
      ('-1', null),
      ('', null),
      ('a', null),
    ]) {
      expect(feeSharePointsOf(typed), points, reason: typed);
    }
  });

  test('a draft by share sends the share and no amount, and one without a share is stopped', () {
    SessionFeeRuleDraft draft(FeeBasis basis, int? share) => SessionFeeRuleDraft(
      engagementId: 'e',
      basis: basis,
      amountMinor: basis == FeeBasis.share ? null : 2500,
      sharePoints: share,
      validFrom: DateTime(2026),
    );
    expect(draft(FeeBasis.share, 6000).toJson(), containsPair('share_points', 6000));
    expect(draft(FeeBasis.share, 6000).toJson(), containsPair('amount_minor', 0));
    expect(draft(FeeBasis.hour, 6000).toJson(), isNot(contains('share_points')));
    expect(feeRuleProblem(draft(FeeBasis.share, 6000), const []), isNull);
    expect(feeRuleProblem(draft(FeeBasis.share, null), const []), FeeRuleProblem.share);
    expect(feeRuleProblem(draft(FeeBasis.share, 10001), const []), FeeRuleProblem.share);
    expect(SessionFeeRefusalReason.of('{"reason": "share"}'), SessionFeeRefusalReason.share);
  });

  test('the answers of the server are read, one of a newer server too', () {
    final json = <String, Object?>{
      'id': 's', 'supplier_id': 'sup', 'period_start': '2026-05-01', 'period_end': '2026-06-01', 'currency': 'EUR',
      'state': 'proposed', 'revision': 1, 'total_minor': 1200,
      'lines': [
        {'id': 'l', 'kind': 'session', 'basis': 'share', 'share_points': 6000, 'worth_minor': 2000,
         'worth_missing': ['membership', 'brand_new'], 'rate_minor': 0, 'fee_minor': 1200},
        {'id': 'm', 'kind': 'session', 'basis': 'by_moon', 'rate_minor': 5, 'fee_minor': 5},
      ],
      'to_settle': [
        {'session_id': 'x', 'revision': 1, 'practitioner_id': 'p', 'day': '2026-05-03', 'starts_at': '2026-05-03T18:00:00Z',
         'reason': 'worth_open', 'worth_missing': ['to_pay']},
      ],
      'worth_changed': [
        {'line_id': 'o', 'day': '2026-04-02', 'share_points': 6000, 'worth_then': 12900, 'worth_now': 10900,
         'fee_paid': 7740, 'fee_now': 6540},
      ],
    }; //
    final read = SessionFeeStatement.fromJson(json);
    expect(read.lines.first.worthMissing, [FeeWorthGap.membership, FeeWorthGap.other]);
    expect((read.lines.first.sharePoints, read.lines.first.worthMinor), (6000, 2000));
    expect(read.lines.last.basis, isNull);
    expect(read.toSettle.single.reason, FeeSettleReason.worthOpen);
    expect(read.toSettle.single.worthMissing, [FeeWorthGap.toPay]);
    expect((read.worthChanged.single.worthNow, read.worthChanged.single.feeNow), (10900, 6540));
    expect(SessionFeeStatement.fromJson({...json}..remove('worth_changed')).worthChanged, isEmpty);
  });

  test('a proposal whose share, worth or gaps changed is not unchanged', () {
    // the fee stays the same in each: what it was reckoned from is what the person has to read again
    for (final after in [
      _line(share: 5999),
      _line(worth: 14901),
      _line(missing: const [FeeWorthGap.membership]),
    ]) {
      expect(FeeStatementChanges.between(_with(_line()), _with(after)).changed, hasLength(1));
    }
    expect(FeeStatementChanges.between(_with(_line()), _with(_line())).changed, isEmpty);
  });
}
