// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads on top of a statement, and before a file is imported:
// whether the figures add up, whether a statement is missing before it, and
// how much of it is explained.

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/bank/bank_statement_check.dart';
import '../bank_statement_check_words.dart';

/// The three answers of [check], each on a line of its own. [explained] is
/// left out before an import: nothing is matched yet.
class BankStatementCheckNote extends StatelessWidget {
  const BankStatementCheckNote({required this.check, required this.currency, this.explained = true, super.key});

  final BankStatementCheck check;
  final String currency;
  final bool explained;

  @override
  Widget build(BuildContext context) {
    final words = BankStatementCheckWords(context.l10n, check, appFormatOf(context).moneyIn(currency).formatMinor);
    return Column(
      key: const ValueKey('bank-check'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(words.sum, key: const ValueKey('bank-check-sum')),
        if (words.workedOut case final workedOut?) Text(workedOut),
        _Answer(
          key: const ValueKey('bank-check-continuity'),
          good: check.continuity == BankContinuity.follows,
          wrong: check.continuity == BankContinuity.missing,
          text: words.continuity,
        ),
        if (explained)
          Text(
            words.explained,
            key: const ValueKey('bank-check-explained'),
          ),
      ],
    );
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
