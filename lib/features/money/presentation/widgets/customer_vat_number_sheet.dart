// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Adds a VAT number a customer has in another country, and asks before one is removed. The number names its country itself, so nothing else is asked; a refusal is
// said in the sheet, and what was typed stays.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../providers/customer_contact_providers.dart' show CustomerKey;
import '../../providers/customer_vat_number_providers.dart';

/// Asks for a further VAT number of [customer] and keeps it.
Future<bool> showCustomerVatNumberSheet(BuildContext context, CustomerKey customer) {
  final l10n = context.l10n;
  final number = TextEditingController();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.customerVatNumberAdd,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('customer-vat-number-save'),
      onDispose: number.dispose,
      onSubmit: () async {
        final saved = SavedTables(ref, const ['customer_vat_numbers']);
        final commands = ref.read(customerVatNumberCommandsProvider);
        switch (await commands.save(customer.workspaceId, customer.subjectId, number.text)) {
          case CommandDone():
            await saved.readAgain();
            return null;
          case CommandRefused(:final refusal):
            return knownRefusalText(l10n, refusal) ?? causeUnknown(l10n, l10n.customerVatNumberSaveFailed);
          default:
            return causeUnknown(l10n, l10n.customerVatNumberSaveFailed);
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('customer-vat-number'),
          controller: number,
          label: l10n.billingCustomerVatId,
          helper: l10n.customerVatNumberHint,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
        ),
      ],
    ),
  );
}

/// Asks once whether the number [vatId] goes from the customer's record; true when the person agrees.
Future<bool> confirmVatNumberRemoval(BuildContext context, String vatId) async {
  final l10n = context.l10n;
  final agreed = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l10n.customerVatNumberRemoveTitle(vatId)),
      content: Text(l10n.customerVatNumberRemoveText, key: const ValueKey('customer-vat-number-remove-text')),
      actions: [
        TextButton(
          key: const ValueKey('customer-vat-number-remove-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('customer-vat-number-remove-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.customerVatNumberRemove),
        ),
      ],
    ),
  );
  return agreed ?? false;
}
