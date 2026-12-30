// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app reads the till's entries of the books whole: their kinds and roles,
// the receipts a day sums up and the day of a late sale, each with words in the
// five languages.
import 'package:deskilo/features/money/presentation/books/book_chart_words.dart';
import 'package:deskilo/features/money/presentation/posting_kind_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/till_day_postings.dart';

void main() {
  test('every entry of the till is read, balanced, with its receipts and its day of sale', () {
    final set = PostingSet.fromJson({
      'postings': [
        tillDayJson(),
        ...tillCorrectionJson(),
        for (final kind in ['till_payment', 'till_payment_reversed']) {...tillCorrectionJson().last, 'kind': kind},
        {...tillDayJson(), 'part': 2, 'date': '2026-12-13', 'receipts': null},
      ],
      'blockers': const <Object?>[],
    });
    expect(set.unreadable, 0);
    expect(set.postings.map((p) => p.kind), [
      PostingKind.tillDay,
      PostingKind.tillCorrection,
      PostingKind.tillRefund,
      PostingKind.tillPayment,
      PostingKind.tillPaymentReversed,
      PostingKind.tillDay,
    ]);
    expect(set.postings.every((p) => p.balanced), isTrue);
    final day = set.postings.first;
    expect(day.receipts, (first: 'T-1', last: 'T-7', count: 7));
    expect(day.lines.map((l) => l.role).toSet(), {
      BookRole.cash, BookRole.cardReceipts, BookRole.revenue, BookRole.vatOutput, BookRole.cashDifference,
    });
    expect(set.postings[1].soldOn, DateTime.parse('2026-11-30'));
    expect((set.postings.last.part, set.postings.last.receipts), (2, null));
  });

  test('a kind the build does not know is still named and left out', () {
    final set = PostingSet.fromJson({
      'postings': [tillDayJson(), {...tillDayJson(), 'kind': 'till_other', 'document_id': 'x'}],
      'blockers': const <Object?>[],
    });
    expect(set.postings.length, 1);
    expect(set.blockers.single.block, PostingBlock.unreadable);
    expect(set.blockers.single.subject, 'x');
  });

  test('what is sold at the till has one customer, and no document loses its own', () {
    const member = PostingParty(kind: 'member', number: 'M1', name: 'Ann');
    final parties = withTillCustomers(tillPostings(), const {'invoice': member});
    expect(parties['correction-1'], same(tillCustomers));
    expect(parties['invoice'], same(member));
    expect(PostingKind.tillPayment.isTillSale, isFalse);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    test('$locale has its own words for each role, kind and qualifier of the till', () {
      final l = lookupAppLocalizations(locale);
      final words = [
        for (final r in [BookRole.cash, BookRole.cardReceipts, BookRole.cashDifference]) bookRoleLabel(l, r),
        for (final k in PostingKind.values.where((k) => k.wire.startsWith('till_'))) postingKindLabel(l, k),
      ];
      expect(words.toSet().length, words.length, reason: 'no two of them read alike');
      expect(words.any((w) => w.contains('till_')), isFalse);
      for (final (role, q) in [
        (BookRole.cardReceipts, 'other'),
        (BookRole.clearing, 'cash_deposit'),
        (BookRole.clearing, 'supplier_bill'),
        (BookRole.clearing, 'refused_sale'),
      ]) {
        expect(bookKindLabel(l, role, q), isNot(endsWith('· $q')));
      }
      final [day, correction, _] = tillPostings();
      expect(postingText(l, day), allOf(startsWith('Z-2026-1 '), contains('T-1'), contains('T-7'), contains('7')));
      expect(postingText(l, correction), contains('30.11.2026'));
    });
  }

  test('one receipt is named once, and an entry without the till keeps its text', () {
    final l = lookupAppLocalizations(AppLocalizations.supportedLocales.firstWhere((x) => x.languageCode == 'en'));
    final one = PostingSet.fromJson({
      'postings': [{...tillDayJson(), 'receipts': {'first': 'T-1', 'last': 'T-1', 'count': 1}}],
      'blockers': const <Object?>[],
    }).postings.single;
    expect(postingText(l, one), 'Z-2026-1 Day at the till, 1 receipt, T-1');
    expect(postingTillText(l, tillPostings().last), '');
    expect(bookKindLabel(l, BookRole.clearing, 'stripe'), endsWith('· stripe'));
  });
}
