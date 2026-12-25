// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads on top of a statement, and before a file is imported:
// whether the figures add up, whether a statement is missing before it, and
// how much of it is explained.

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_statement_check.dart';

/// The three answers of [check], each on a line of its own. [explained] is
/// left out before an import: nothing is matched yet.
class BankStatementCheckNote extends StatelessWidget {
  const BankStatementCheckNote({required this.check, required this.currency, this.explained = true, super.key});

  final BankStatementCheck check;
  final String currency;
  final bool explained;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currency).formatMinor;
    return Column(
      key: const ValueKey('bank-check'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_sum(l10n, money), key: const ValueKey('bank-check-sum')),
        if (check.openingWorkedOut) Text(l10n.bankCheckWorkedOut),
        _Answer(
          key: const ValueKey('bank-check-continuity'),
          good: check.continuity == BankContinuity.follows,
          wrong: check.continuity == BankContinuity.missing,
          text: switch (check.continuity) {
            BankContinuity.first => l10n.bankCheckFirst,
            BankContinuity.follows => l10n.bankCheckFollows,
            BankContinuity.missing => l10n.bankCheckMissing(money(check.missingCents ?? 0)),
            BankContinuity.overlaps => l10n.bankCheckOverlaps,
            BankContinuity.unknown => l10n.bankCheckUnknown,
          },
        ),
        if (explained)
          Text(
            l10n.bankCheckExplained(check.explained, check.movements),
            key: const ValueKey('bank-check-explained'),
          ),
      ],
    );
  }

  /// The three figures and whether they add up, as far as the bank states them.
  String _sum(AppLocalizations l10n, String Function(int) money) {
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
}

/// One answer with its sign: the words alone say it too.
class _Answer extends StatelessWidget {
  const _Answer({required this.text, required this.good, required this.wrong, super.key});

  final String text;
  final bool good;
  final bool wrong;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (good || wrong) ...[
        Icon(
          good ? Icons.check : Icons.warning_amber_outlined,
          size: IconTheme.of(context).size,
          color: wrong ? Theme.of(context).colorScheme.error : null,
        ),
        const SizedBox(width: AppSpacing.sm),
      ],
      Expanded(child: Text(text)),
    ],
  );
}
