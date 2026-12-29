// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of December paid at the till in January: the export of its year
// asks the books of that day, and is refused when they have no account for the
// cash.
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/application/till_payments_beyond.dart';
import 'package:deskilo/features/money/domain/book_profile_repository.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_test_requests.dart';
import 'support/seeded_export_year.dart';

/// Answers every reading of the entries with [set] and keeps what was asked.
class _Books implements BookProfileRepository {
  _Books(this.set);

  final PostingSet set;
  final List<String> asked = [];

  @override
  Future<PostingSet> fetchPostings(String workspaceId, String issuerSiteId, DateTime from, DateTime to) async {
    asked.add('$issuerSiteId ${isoDay(from)} ${isoDay(to)}');
    return set;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// The book of 2026 of the issuer s1.
final _read = JournalPosted(
  const [],
  year: FiscalYear(DateTime(2026), DateTime(2026, 12, 31)),
  book: BookProfile(
    id: 'b1', workspaceId: 'w', issuerSiteId: 's1', externalSystem: '', fiscalYearStartMonth: 1, fiscalYearStartDay: 1, authority: BookAuthority.localBook, basis: AccountingBasis.accrual,
    effectiveFrom: DateTime(2026), functionalCurrency: 'EUR', revision: 1,
  ),
);

/// What the reading of [set] gives for [days].
Future<({List<Posting> postings, GenericJournal? stopped})> _beyond(_Books books, List<DateTime> days) =>
    TillPaymentsBeyond(books).read('w', year: _read, days: days);

void main() {
  test('only the days of payment outside the year are asked for, once', () async {
    expect(paymentDaysBeyond(_read.year, datevYear, SeededExportYear.acceptanceMatches), isEmpty);
    expect(
      paymentDaysBeyond(FiscalYear(DateTime(2020), DateTime(2020, 12, 31)), datevYear, SeededExportYear.acceptanceMatches),
      isNotEmpty,
    );
    final books = _Books(const PostingSet([], []));
    await _beyond(books, const []);
    expect(books.asked, isEmpty);
    await _beyond(books, [DateTime(2027, 1, 9), DateTime(2027, 1, 4)]);
    expect(books.asked, ['s1 2027-01-04 2027-01-09']);
  });

  test('cash without an account stops the file, what else those days miss does not', () async {
    Future<GenericJournal?> stopped(PostingBlock block, String subject) async =>
        (await _beyond(_Books(PostingSet(const [], [PostingBlocker(block, subject)])), [DateTime(2027, 1, 4)])).stopped;
    expect(
      await stopped(PostingBlock.unmappedRole, 'cash'),
      isA<JournalBlocked>().having((j) => j.subjects, 'subjects', ['cash']),
    );
    expect(await stopped(PostingBlock.unmappedRole, 'card_receipts:other'), isA<JournalBlocked>());
    expect(await stopped(PostingBlock.unreadable, 'x'), isA<JournalUnreadable>());
    expect(await stopped(PostingBlock.unmappedRole, 'expenses'), isNull);
  });
}
