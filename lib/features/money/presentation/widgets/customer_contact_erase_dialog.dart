// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question asked before a contact of a customer is erased: the person's
// name, e-mail and phone leave the customer, and an order that named them keeps
// its own copy. Kept apart from the contacts section so the question can be
// opened, and tested, on its own.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';

/// Asks whether the contact [name] is to be erased; true only when the person confirms.
Future<bool> askCustomerContactErase(BuildContext context, String name) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.editorToolErase),
      content: Text(l10n.customerContactEraseAsk(name)),
      actions: [
        TextButton(
          key: const ValueKey('customer-contact-erase-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('customer-contact-erase-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.editorToolErase),
        ),
      ],
    ),
  );
  return sure ?? false;
}
