// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From which day the accounts apply, which documents an existing chart leaves
// out, and the refusal of an empty journal.
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/book_start.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

BookPeriod _closed(DateTime from, DateTime to, {DateTime? reopened}) =>
    BookPeriod(id: 'p', from: from, to: to, reason: BookPeriodReason.values.first, reopenedAt: reopened);

void main() {
  final today = DateTime(2026, 12, 22);

  test('the start of the fiscal year that holds the first document', () {
    expect(bookStartDay(documentDays: [DateTime(2026, 5, 3)], today: today), DateTime(2026));
    expect(bookStartDay(documentDays: const [], today: today), DateTime(2026));
    expect(
      bookStartDay(documentDays: [DateTime(2026, 5, 3)], today: today, fiscalMonth: 7),
      DateTime(2025, 7),
    );
  });

  test('a closed period is never changed; a reopened one does not count', () {
    final days = [DateTime(2026, 2)];
    final from = DateTime(2026), to = DateTime(2026, 3, 31);
    expect(bookStartDay(documentDays: days, today: today, periods: [_closed(from, to)]), DateTime(2026, 4));
    expect(bookStartDay(documentDays: days, today: today, periods: [_closed(from, to, reopened: today)]), from);
  });

  test('the documents older than the accounts are counted, and every kind is moved', () {
    final mappings = [
      for (final role in BookRole.values)
        if (bookRoleRequired(role))
          BookMapping(id: role.wire, workspaceId: 'w', issuerSiteId: 's1', role: role, accountId: 'a', effectiveFrom: today, revision: 1),
    ];
    final days = [DateTime(2026, 3), DateTime(2026, 4), DateTime(2026, 5), today];
    ({int count, DateTime before})? left(List<BookMapping> m) =>
        documentsBeforeAccounts(mappings: m, siteId: 's1', start: DateTime(2026), documentDays: days);
    expect(left(mappings), (count: 3, before: today));
    expect(left(const []), isNull);
    expect(mappingsToMove(mappings, 's1', DateTime(2026)), hasLength(mappings.length));
    expect(mappingsToMove(mappings, 's1', today), isEmpty);
  });

  test('documents without an issuer are named with their count, not as unreadable', () {
    final set = PostingSet.fromJson(const {
      'postings': <Object?>[],
      'blockers': [
        {'block': 'documents_without_issuer', 'subject': 'INV-1', 'count': 4},
      ],
    });
    expect(set.unreadable, 0);
    expect((set.blockers.single.block, set.blockers.single.count), (PostingBlock.documentsWithoutIssuer, 4));
  });
}
