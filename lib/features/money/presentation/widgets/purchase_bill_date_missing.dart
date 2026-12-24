// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';

/// Says that a draft bill cannot be sent without its date. True when the person wants to give it now.
class PurchaseBillDateMissing extends StatelessWidget {
  const PurchaseBillDateMissing({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    content: Text(context.l10n.purchaseBillDateMissing, key: const ValueKey('purchase-date-missing')),
    actions: [
      TextButton(
        key: const ValueKey('purchase-date-missing-cancel'),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
      ),
      FilledButton(
        key: const ValueKey('purchase-date-missing-edit'),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(context.l10n.taskWizardEdit),
      ),
    ],
  );
}
