// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- commit a direct engagement: the customer, what is ordered and
// how much of it, before any invoice exists. Nothing is invoiced or paid by it.
// The quantity is read exactly, in the reader's number format; a mistake is
// shown under its field and nothing is sent. #4635 -- the request identity
// follows what is asked: the same content after a lost answer is the same
// request, so the server answers it once; corrected content is a new request.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/service_fulfilment_commands.dart';
import '../../domain/billing_customer.dart';
import '../../domain/service_fulfilment.dart';
import '../was_member_text.dart';
import '../widgets/line_unit_picker.dart';
import 'engagement_text.dart';

/// Opens the sheet; the id of the engagement it added, or null when none was.
Future<String?> showDirectEngagementSheet(
  BuildContext context, {
  required ServiceFulfilmentCommands commands,
  required String workspaceId,
  required List<BillingParty> customers,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({'description': '', 'quantity': '1'});
  final locale = Localizations.localeOf(context).toLanguageTag();
  String? customer;
  var unit = '';
  var intent = SameIntent();
  String? added;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.engagementDirectTitle,
      submitLabel: l10n.engagementSave,
      submitKey: const ValueKey('engagement-direct-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (customer == null) 'customer': l10n.quoteChooseCustomer,
        if (fields['description'].text.trim().isEmpty) 'description': l10n.engagementDescriptionMissing,
        if (exactQuantityFromInput(fields['quantity'].text, locale: locale).value == null)
          'quantity': l10n.engagementQuantityMissing,
      },
      onSubmit: () async {
        final quantity = exactQuantityFromInput(fields['quantity'].text, locale: locale).value!;
        final input = DirectEngagementInput(
          subjectId: customer!,
          description: fields['description'].text.trim(),
          quantity: quantity.text,
          unit: unit,
        );
        final outcome = await commands.openDirect(
          workspaceId,
          requestId: intent.idFor([input.subjectId, input.description, input.quantity, input.unit].join('\u001f')),
          input: input,
        );
        switch (outcome) {
          case CommandDone(:final value):
            added = value.fulfilment.id;
            return null;
          case CommandRefused(refusal: Refusal(cause: final FulfilmentRefusal refusal)):
            intent = SameIntent(); // a refusal wrote nothing: the next try is a new request
            return engagementRefusalText(l10n, refusal);
          case _:
            return l10n.engagementUnreached; // the same content keeps its request identity
        }
      },
      builder: (context, refresh) => [
        AppDropdownField<String>(
          key: const ValueKey('engagement-direct-customer'),
          fieldKey: 'customer',
          label: l10n.invoicingColCustomer,
          hint: l10n.quoteChooseCustomer,
          value: customer,
          items: [
            for (final c in customers)
              (c.subjectId, nameWithWasMember(context, customerNameText(l10n, c.displayName), c.wasMember)),
          ],
          onChanged: (v) {
            customer = v;
            refresh();
          },
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('engagement-direct-description'),
          controller: fields['description'],
          fieldKey: 'description',
          label: l10n.engagementFieldDescription,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('engagement-direct-quantity'),
          controller: fields['quantity'],
          fieldKey: 'quantity',
          label: l10n.standaloneInvoiceLineQuantity,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\s]'))],
        ),
        const FormGap(),
        // #4471 -- the unit is one of the business's units of measure, never typed.
        LineUnitPicker(
          key: const ValueKey('engagement-direct-unit'),
          workspaceId: workspaceId,
          value: unit,
          label: l10n.standaloneInvoiceLineUnit,
          onChanged: (code) {
            unit = code;
            refresh();
          },
        ),
      ],
    ),
  ).then((_) => added);
}
