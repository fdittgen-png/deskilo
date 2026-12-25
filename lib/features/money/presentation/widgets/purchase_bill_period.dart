// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The period of a contract a bill is recorded for: said in the form, and, once saved, when the bill could not be matched.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_expected.dart';
import 'expected_period_text.dart';

/// Says which [periods] the bill is for and what follows its save; [onDrop] makes it a plain bill again.
class PurchaseBillPeriod extends StatelessWidget {
  const PurchaseBillPeriod({required this.periods, required this.onDrop, super.key});

  final List<ExpectedOccurrence> periods;
  final VoidCallback onDrop;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return ListTile(
      key: const ValueKey('purchase-bill-period'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_available_outlined),
      title: Text(
        l10n.purchaseBillForPeriod(
          expectedPeriodsText(l10n, format, periods),
          format.dates(DateShape.date).format(periods.first.dueOn),
        ),
      ),
      subtitle: Text(l10n.purchaseBillForPeriodHint),
      trailing: IconButton(
        key: const ValueKey('purchase-bill-period-drop'),
        tooltip: l10n.purchaseBillForPeriodDrop,
        onPressed: onDrop,
        icon: const Icon(Icons.close),
      ),
    );
  }
}

/// Says that the saved bill was not matched to its period, and how the person does it.
Future<void> tellBillNotMatched(BuildContext context) => showAppDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    scrollable: true,
    content: Text(context.l10n.purchaseBillNotMatched, key: const ValueKey('purchase-not-matched')),
    actions: [
      TextButton(
        key: const ValueKey('purchase-not-matched-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ],
  ),
);
