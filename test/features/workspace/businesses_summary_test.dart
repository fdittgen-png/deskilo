// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the summary of a person's businesses as a composition of its sources: each business read on its own (one
// that failed or is withheld keeps its card and adds nothing), amounts totalled only within one currency, who runs a
// business, and where the person opens.
import 'package:deskilo/features/workspace/domain/businesses_summary.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _row(String id, String currency, {int? overdue, int? count, String? withheld, bool failed = false}) => {
  'workspace_id': id,
  'name': 'Business $id',
  'currency': currency,
  'bookings_today': 3,
  'sessions_today': null,
  'unpaid_count': 4,
  'overdue_count': count,
  'overdue_minor': overdue,
  'withheld': withheld,
  'failed': failed,
};

Member _member(String ws, {bool owner = false, bool admin = false, MemberStatus status = MemberStatus.active}) =>
    Member(id: 'm-$ws', workspaceId: ws, userId: 'u-1', isAdmin: admin, isOwner: owner, status: status);

Workspace _workspace(String id) =>
    Workspace(id: id, name: id, countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: id);

void main() {
  test('a row is read as the server writes it; a failed or withheld business has no figures', () {
    final rows = businessSummariesOf([
      _row('a', 'EUR', overdue: 12000, count: 2),
      _row('b', 'CHF', withheld: 'not_permitted'),
      _row('c', 'EUR', failed: true),
    ]);
    expect(rows.map((r) => r.workspaceId), ['a', 'b', 'c']);
    expect(rows[0].hasFigures, isTrue);
    expect(rows[0].overdueMinor, 12000);
    expect(rows[1].withheld, SummaryWithheld.notPermitted);
    expect(rows[1].hasFigures, isFalse);
    expect(rows[2].failed, isTrue);
    expect(rows[2].hasFigures, isFalse);
    expect(businessSummariesOf(null), isEmpty);
    expect(SummaryWithheld.of('next_year'), SummaryWithheld.none);
  });

  test('amounts are totalled within one currency only, never across currencies', () {
    final rows = businessSummariesOf([
      _row('lyon', 'EUR', overdue: 10000, count: 1),
      _row('milan', 'EUR', overdue: 25000, count: 2),
      _row('zurich', 'CHF', overdue: 99900, count: 3),
    ]);
    final totals = summaryTotalsOf(rows);
    expect(totals, hasLength(1), reason: 'CHF is held by one business: no total of its own');
    expect(totals.single.currency, 'EUR');
    expect(totals.single.overdueMinor, 35000);
    expect(totals.single.overdueCount, 3);
    expect(totals.single.incomplete, isFalse);
  });

  test('a business that gave no figure leaves its currency incomplete, and adds nothing', () {
    final totals = summaryTotalsOf(businessSummariesOf([
      _row('a', 'EUR', overdue: 10000, count: 1),
      _row('b', 'EUR', withheld: 'not_permitted'),
      _row('c', 'EUR', failed: true),
    ]));
    expect(totals.single.overdueMinor, 10000);
    expect(totals.single.businesses, 3);
    expect(totals.single.incomplete, isTrue);
  });

  test('a person runs a business they own or administer, never one they are a plain member of', () {
    final workspaces = [_workspace('a'), _workspace('b'), _workspace('c'), _workspace('d')];
    expect(
      businessesRunBy([
        _member('a', owner: true),
        _member('b', admin: true),
        _member('c'),
        _member('d', owner: true, status: MemberStatus.exited),
      ], workspaces),
      2,
    );
  });

  test('the summary is where a person who runs two businesses or more opens, unless switched off or declined', () {
    expect(opensOnSummary(featureOn: true, businessesRun: 2, lastBusinessChosen: false), isTrue);
    expect(opensOnSummary(featureOn: true, businessesRun: 1, lastBusinessChosen: false), isFalse,
        reason: 'one business keeps today\'s landing');
    expect(opensOnSummary(featureOn: false, businessesRun: 3, lastBusinessChosen: false), isFalse);
    expect(opensOnSummary(featureOn: true, businessesRun: 3, lastBusinessChosen: true), isFalse);
  });
}
