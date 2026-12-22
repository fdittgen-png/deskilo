// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of one address of a customer: its label, who takes the goods, the
// postal address, a phone, a note and whether it is the default for a delivery.
// The rules are checked before anything is sent; what the server refuses is said
// in the sheet, which stays open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_address.dart';
import '../../providers/customer_address_providers.dart';
import '../../providers/customer_contact_providers.dart' show CustomerKey;
import 'postal_address_fields.dart';

/// What the refusal of a change of an address says.
String customerAddressProblemText(AppLocalizations l10n, CustomerAddressProblem problem) => switch (problem) {
  CustomerAddressProblem.labelInvalid => l10n.customerAddressLabelInvalid(CustomerAddressLimits.label),
  CustomerAddressProblem.placeMissing => l10n.customerAddressPlaceMissing,
  CustomerAddressProblem.tooLong => l10n.customerAddressTooLong,
  CustomerAddressProblem.countryUnknown => l10n.customerAddressCountryUnknown,
  CustomerAddressProblem.unknown => l10n.customerAddressUnknown,
  CustomerAddressProblem.archived => l10n.customerAddressArchivedRefused,
  CustomerAddressProblem.stale => l10n.customerAddressStale,
  CustomerAddressProblem.customerGone => l10n.billingCustomerGone,
  CustomerAddressProblem.notAllowed => l10n.billingCustomerNotAllowed,
  CustomerAddressProblem.failed => l10n.customerAddressSaveFailed,
};

/// Opens the sheet of [address] of the customer [customer], or of a new one (null). It saves through its own scope.
Future<void> showCustomerAddressSheet(BuildContext context, {required CustomerKey customer, CustomerAddress? address}) async {
  final l10n = context.l10n;
  final form = _AddressForm(address);
  // one request per content, so a save sent again after a lost answer makes no second address
  final requests = <String, String>{};
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: address == null ? l10n.customerAddressNewTitle : l10n.customerAddressEditTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('customer-address-save'),
      onDispose: form.fields.dispose,
      validate: () => form.problems(l10n),
      onSubmit: () async {
        final draft = form.read();
        final problem = await ref.read(customerAddressCommandsProvider).save(
          customer.workspaceId,
          customer.subjectId,
          draft,
          existing: address,
          requestId: requests.putIfAbsent('${draft.toWire()}', newRequestId),
        );
        if (ref.context.mounted) ref.invalidate(customerAddressesProvider(customer));
        return problem == null ? null : customerAddressProblemText(l10n, problem);
      },
      builder: (context, refresh) => form.widgets(l10n, refresh),
    ),
  );
}

/// The state of one open sheet: its fields and the mark for deliveries.
class _AddressForm {
  _AddressForm(this.existing)
    : defaultForDelivery = existing?.draft.defaultForDelivery ?? false,
      fields = FormControllers({
        CustomerAddressFields.label: existing?.draft.label ?? '',
        CustomerAddressFields.recipient: existing?.draft.recipient ?? '',
        CustomerAddressFields.street: existing?.draft.street ?? '',
        CustomerAddressFields.postalCode: existing?.draft.postalCode ?? '',
        CustomerAddressFields.city: existing?.draft.city ?? '',
        'country': existing?.draft.countryCode ?? '',
        CustomerAddressFields.phone: existing?.draft.phone ?? '',
        CustomerAddressFields.note: existing?.draft.note ?? '',
      });

  /// The address as it was read; null for a new one.
  final CustomerAddress? existing;
  final FormControllers fields;
  bool defaultForDelivery;

  late final _postal = PostalAddressFields(
    fields,
    prefix: 'customer-address',
    saved: switch (existing?.draft) {
      null => null,
      final saved => (country: saved.countryCode, subdivision: saved.subdivision),
    },
  );

  /// The address as entered.
  CustomerAddressDraft read() => CustomerAddressDraft(
    label: fields.text(CustomerAddressFields.label),
    recipient: fields.text(CustomerAddressFields.recipient),
    street: fields.text(CustomerAddressFields.street),
    postalCode: fields.text(CustomerAddressFields.postalCode),
    city: fields.text(CustomerAddressFields.city),
    subdivision: _postal.subdivision,
    countryCode: fields.text('country'),
    phone: fields.text(CustomerAddressFields.phone),
    note: fields.text(CustomerAddressFields.note),
    defaultForDelivery: defaultForDelivery,
  );

  /// What is wrong with the fields, each under its own.
  FieldErrors problems(AppLocalizations l10n) => {
    for (final e in validateCustomerAddress(read()).entries) e.key: customerAddressProblemText(l10n, e.value),
    ..._postal.problems(l10n),
  };

  /// The fields; an archived address is offered no mark for deliveries.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh) => [
    AppTextField(
      key: const ValueKey('customer-address-label'),
      controller: fields[CustomerAddressFields.label],
      fieldKey: CustomerAddressFields.label,
      label: l10n.customerAddressLabel,
      helper: l10n.customerAddressLabelHint,
      autofocus: true,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('customer-address-recipient'),
      controller: fields[CustomerAddressFields.recipient],
      fieldKey: CustomerAddressFields.recipient,
      label: l10n.customerAddressRecipient,
    ),
    const FormGap(),
    ..._postal.widgets(l10n, refresh),
    const FormGap(),
    AppTextField(
      key: const ValueKey('customer-address-phone'),
      controller: fields[CustomerAddressFields.phone],
      fieldKey: CustomerAddressFields.phone,
      label: l10n.billingCustomerPhone,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumber],
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('customer-address-note'),
      controller: fields[CustomerAddressFields.note],
      fieldKey: CustomerAddressFields.note,
      label: l10n.supplierContactNote,
    ),
    if (!(existing?.archived ?? false))
      AppSwitchRow(
        key: const ValueKey('customer-address-default'),
        title: l10n.customerAddressDefault,
        subtitle: l10n.customerAddressDefaultHint,
        value: defaultForDelivery,
        onChanged: (v) {
          defaultForDelivery = v;
          refresh();
        },
      ),
  ];
}
