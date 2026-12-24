// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier's bill is refused for, at the top of its form.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_error_summary.dart';

/// A field in error: the key the form focuses it by, and its label.
typedef BillFieldProblem = ({String field, String label});

/// The fields in error, each named and a link to it.
class PurchaseBillProblems extends StatelessWidget {
  const PurchaseBillProblems({required this.problems, required this.onGo, super.key});

  final List<BillFieldProblem> problems;

  /// Moves the focus to the field of that key.
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) => problems.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormErrorSummary(
              count: problems.length,
              onGoToFirst: () => onGo(problems.first.field),
              problems: [
                for (final p in problems) (key: ValueKey('purchase-problem-${p.field}'), label: p.label, onGo: () => onGo(p.field)),
              ],
            ),
            Text(
              context.l10n.purchasesInvalid,
              key: const ValueKey('purchase-invalid'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        );
}
