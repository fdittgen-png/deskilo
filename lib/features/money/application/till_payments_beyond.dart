// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments of a year's invoices that came in outside the year of the books,
// as an invoice of December paid at the till in January. A file that takes the
// payments from the invoices holds them, so it needs the books of those days to
// know which of them lie in the drawer.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../domain/book_profile_repository.dart';
import 'generic_journal_export.dart';

/// The days outside [period] on which money came in for [invoices].
List<DateTime> paymentDaysBeyond(FiscalYear period, List<Invoice> invoices, Map<String, InvoiceMatch> matches) => [
  for (final i in invoices)
    for (final m in moneyMovesOf(i, matches[i.id]))
      if (!m.out && (isoDay(m.on).compareTo(isoDay(period.from)) < 0 || isoDay(m.on).compareTo(isoDay(period.to)) > 0)) m.on,
];

/// Asks the books about the days outside their year on which money came in.
class TillPaymentsBeyond {
  /// Reads from [_books].
  const TillPaymentsBeyond(this._books);

  final BookProfileRepository _books;

  /// The entries of the book of [year] on [days], read once from the first to
  /// the last of them, or what stops the file: an entry nobody here can read, or
  /// money of the till without an account. Whatever else those days still miss is
  /// a question for the file of their own year.
  Future<({List<Posting> postings, GenericJournal? stopped})> read(
    String workspaceId, {
    required JournalPosted year,
    required List<DateTime> days,
  }) async {
    final issuer = year.book?.issuerSiteId;
    if (issuer == null || days.isEmpty) return (postings: const <Posting>[], stopped: null);
    final sorted = [...days]..sort();
    final set = await _books.fetchPostings(workspaceId, issuer, sorted.first, sorted.last);
    if (set.unreadable > 0) return (postings: const <Posting>[], stopped: JournalUnreadable(set.unreadable));
    final roles = {
      for (final b in set.blockers)
        if (_tillRoles.contains(b.subject.split(':').first)) b.subject,
    };
    return (
      postings: set.postings,
      stopped: roles.isEmpty ? null : JournalBlocked([...roles]),
    );
  }
}

/// The roles of the money the till takes, as the server names them.
final _tillRoles = {BookRole.cash.wire, BookRole.cardReceipts.wire};
