// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences that say whether a statement can be trusted: one wording for
// the page, the preview of an import and the printed report.

import '../../../l10n/app_localizations.dart';
import '../domain/bank/bank_statement_check.dart';

/// What [check] says in words; [money] writes an amount in the reader's format.
class BankStatementCheckWords {
  const BankStatementCheckWords(this.l10n, this.check, this.money);

  final AppLocalizations l10n;
  final BankStatementCheck check;
  final String Function(int cents) money;

  /// The three figures and whether they add up, as far as they are known.
  String get sum {
    final (opening, closing) = (check.openingCents, check.closingCents);
    final movements = money(check.movementsCents);
    if (opening == null || closing == null) return l10n.bankCheckSumUnknown(movements);
    final verdict = switch (check.differenceCents) {
      null => l10n.bankCheckSumShared,
      0 => l10n.bankCheckAddsUp,
      final d => l10n.bankCheckDiffers(money(d.abs())),
    };
    return '${l10n.bankCheckSum(money(opening), movements, money(closing))} · $verdict';
  }

  /// That the bank did not state the opening balance; null when it did.
  String? get workedOut => check.openingWorkedOut ? l10n.bankCheckWorkedOut : null;

  /// Whether a statement is missing before this one.
  String get continuity => switch (check.continuity) {
    BankContinuity.first => l10n.bankCheckFirst,
    BankContinuity.follows => l10n.bankCheckFollows,
    BankContinuity.missing => l10n.bankCheckMissing(money(check.missingCents ?? 0)),
    BankContinuity.overlaps => l10n.bankCheckOverlaps,
    BankContinuity.unknown => l10n.bankCheckUnknown,
  };

  /// How many movements wait for nobody any more.
  String get explained => l10n.bankCheckExplained(check.explained, check.movements);

  /// All of them, one under the other, for the report.
  List<String> get all => [sum, ?workedOut, continuity, explained];
}
