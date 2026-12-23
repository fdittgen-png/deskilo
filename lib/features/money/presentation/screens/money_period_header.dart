// SPDX-License-Identifier: AGPL-3.0-or-later




import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/statement.dart';
import '../widgets/month_stepper.dart';
import 'money_screen_ops.dart';

/// The period bar of the Money tab: previous month, the month's name, next
/// month (disabled on the running one) and, when the PDF export is on, the
/// bill export.
class MoneyPeriodHeader extends StatelessWidget {
  const MoneyPeriodHeader({
    super.key,
    required this.ops,
    required this.showExport,
    required this.statement,
  });

  final MoneyScreenOps ops;

  /// The `pdfExport` feature is on.
  final bool showExport;

  /// The visible month's statement; the export waits for it.
  final Statement? statement;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visible = statement;
    return Row(
      children: [
        Expanded(
          child: MonthStepper(
            month: ops.month,
            isLatest: ops.isCurrentPeriod,
            onShift: ops.shiftMonth,
            previousKey: const ValueKey('money-chevron-left'),
            nextKey: const ValueKey('money-chevron-right'),
          ),
        ),
        if (showExport)
          IconButton(
            key: const ValueKey('money-bill-pdf-export'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: l10n.billPdfExport,
            onPressed: visible == null ? null : () => ops.exportBill(visible),
          ),
      ],
    );
  }
}
