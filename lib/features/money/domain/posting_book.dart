// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The issuer's chart as the posting rules read it: which account a role books
// to on a day, and one line of an entry on it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'book_chart.dart';

/// The issuer's chart a posting resolves on.
class PostingBook {
  PostingBook({
    required this.accounts,
    required this.mappings,
    required this.issuerSiteId,
  });

  final List<BookAccount> accounts;
  final List<BookMapping> mappings;
  final String issuerSiteId;
  final _blockers = <String, PostingBlocker>{};

  /// What stopped a role or an amount, each named once.
  List<PostingBlocker> get blockers => _blockers.values.toList();

  void block(PostingBlock block, String subject) =>
      _blockers.putIfAbsent('${block.name}:$subject', () {
        return PostingBlocker(block, subject);
      });

  /// The account [role] (qualified by [qualifier]) books to on [day].
  String? code(BookRole role, DateTime day, {String? qualifier}) {
    final (account, problem) = _resolve(role, day, qualifier);
    if (problem != null) block(problem, role.wire);
    return account?.code;
  }

  /// The kind goods book to on [day]: [goods] where the book has an account
  /// for it, else [otherwise]. Nobody has to map [goods], so an account that
  /// takes no posting is read as none at all and nothing is blocked here.
  BookRole goodsRole(BookRole goods, BookRole otherwise, DateTime day, {String? qualifier}) =>
      _resolve(goods, day, qualifier).$1 == null ? otherwise : goods;

  /// The account of [role] on [day], or what is wrong with it.
  (BookAccount?, PostingBlock?) _resolve(BookRole role, DateTime day, String? qualifier) {
    final m =
        (qualifier == null ? null : _qualified(role, qualifier, day)) ??
        mappingOn(mappings, issuerSiteId, role, day);
    if (m == null) return (null, PostingBlock.unmappedRole);
    final account = accounts.where((a) => a.id == m.accountId).firstOrNull;
    if (account == null || mappingProblem(role, account, issuerSiteId) != null) {
      return (null, PostingBlock.badAccount);
    }
    return (account, null);
  }

  BookMapping? _qualified(BookRole role, String qualifier, DateTime day) {
    BookMapping? best;
    for (final m in mappings) {
      if (m.issuerSiteId != issuerSiteId ||
          m.role != role ||
          m.qualifier != qualifier ||
          m.effectiveFrom.isAfter(day)) {
        continue;
      }
      if (best == null || m.effectiveFrom.isAfter(best.effectiveFrom)) {
        best = m;
      }
    }
    return best;
  }
}

/// A line of [amount] on [role]: positive to [debitSide], negative
/// mirrored, zero dropped. The purchase rules (posting_rules_purchases.dart)
/// build theirs with it too.
PostingLine? postingLine(
  BookRole role,
  String? code,
  AccountingAmount amount, {
  required bool debitSide,
  String? qualifier,
}) {
  if (code == null || amount.minor == 0) return null;
  final zero = AccountingAmount(amount.currency, 0);
  final abs = amount.minor < 0 ? -amount : amount;
  final onDebit = (amount.minor > 0) == debitSide;
  return PostingLine(
    role: role,
    qualifier: qualifier,
    accountCode: code,
    debit: onDebit ? abs : zero,
    credit: onDebit ? zero : abs,
  );
}
