// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Adds a VAT number a customer has in another country. The number names its country itself, so nothing else is asked; a refusal is
// said in the sheet, and what was typed stays.
import 'package:flutter/material.dart';

import '../../../../core/data/app_failure_from.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_kit.dart';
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
        final outcome = await runCommand(
          () => ref.read(customerVatNumberCommandsProvider).save(customer.workspaceId, customer.subjectId, number.text),
          what: 'saving a VAT number of a customer',
        );
        switch (outcome) {
          case CommandDone():
            await saved.readAgain();
            return null;
          case CommandRefused(:final refusal):
            return knownRefusalText(l10n, refusal) ?? l10n.customerVatNumberSaveFailed;
          default:
            return l10n.customerVatNumberSaveFailed;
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
