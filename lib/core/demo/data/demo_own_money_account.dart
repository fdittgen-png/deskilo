// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account of the Demo's books the owner's own money goes to, by the rules of own_money_account_v1: none is asked for
// where another system keeps the books, and none is named while nobody chose one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookAuthority;

import '../../../features/money/domain/book_chart.dart';
import '../../../features/money/domain/book_profile_repository.dart';
import '../../../features/money/domain/posting_rules.dart' show PostingBook;
import 'demo_bank_domain.dart' show BankOwnAccount;

/// The account own money of [workspaceId] goes to on [day] in the books of its site [siteId], as money in or out.
Future<BankOwnAccount> demoOwnMoneyAccount(
  BookProfileRepository books, {
  required String workspaceId,
  required String? siteId,
  required bool isMoneyIn,
  required DateTime day,
}) async {
  final kept = [
    for (final p in await books.fetchBookProfiles(workspaceId))
      if (p.issuerSiteId == siteId && !p.effectiveFrom.isAfter(day)) p,
  ]..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
  if (siteId == null || kept.firstOrNull?.authority == BookAuthority.externalBook) return const BankOwnAccount(asked: false);
  final (:accounts, :mappings) = await books.fetchBookChart(workspaceId);
  final code = PostingBook(accounts: accounts, mappings: mappings, issuerSiteId: siteId)
      .code(BookRole.ownMoney, day, qualifier: isMoneyIn ? 'in' : 'out');
  final account = accounts.where((a) => a.issuerSiteId == siteId && a.code == code).firstOrNull;
  return BankOwnAccount(asked: true, code: account?.code ?? '', name: account?.name ?? '');
}
