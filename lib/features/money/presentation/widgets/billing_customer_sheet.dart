// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the seller's editor of a billing customer: the name or company
// they are billed under, the postal identity, the tax numbers and a contact for
// the invoice. Domain-first: the pure rules run before anything is sent; the
// server's own refusals (a stale revision, no right) come back as a closed
// outcome of the command and are worded here, the sheet staying open.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/customer_capacity.dart';
import '../../../../core/ui/address_region_field.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_customer.dart';
import '../../domain/payment_method.dart';
import '../payment_method_labels.dart';

/// Opens the editor. [existing] edits a customer (at the revision it was read);
/// null creates one. [canSetCapacity] shows the business/person choice, which
/// needs the right to issue invoices. [canSetPaymentMethod] shows how the
/// customer usually pays, which only an order reads (sales orders on). Returns
/// true when something was saved.
Future<bool> showBillingCustomerSheet(
  BuildContext context, {
  required BillingCustomerCommands commands,
  required String workspaceId,
  BillingParty? existing,
  required bool canSetCapacity,
  bool canSetPaymentMethod = false,
  VoidCallback? onStale,
}) {
  final l10n = context.l10n;
  final form = _BillingCustomerForm(
    existing,
    canSetCapacity: canSetCapacity,
    canSetPaymentMethod: canSetPaymentMethod,
    onStale: onStale,
  );
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: existing == null
          ? l10n.billingCustomerNewTitle
          : l10n.billingCustomerEditTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('billing-customer-save'),
      onDispose: form.fields.dispose,
      validate: () {
        final region = form.regionProblem();
        form._regionError = region == null ? null : regionRefusalText(l10n, region);
        return {
          for (final e in commands.check(form.read()).entries) e.key: _problemText(l10n, e.value),
          'billing-customer-region': ?form._regionError,
        };
      },
      onSubmit: () => form.submit(l10n, commands, workspaceId),
      builder: (context, refresh) => form.widgets(context, l10n, refresh),
    ),
  );
}

/// The state of one open editor: its fields, the capacity and the usual payment method being chosen.
class _BillingCustomerForm {
  _BillingCustomerForm(this.existing, {required this.canSetCapacity, required this.canSetPaymentMethod, this.onStale})
    : _subdivision = existing?.draft.subdivision ?? '',
      capacity = existing?.capacity,
      paymentMethod = existing?.paymentMethod,
      fields = FormControllers({
        'courtesy': existing?.draft.courtesy ?? '',
        'firstName': existing?.draft.firstName ?? '',
        'lastName': existing?.draft.lastName ?? '',
        'company': existing?.draft.company ?? '',
        'street': existing?.draft.street ?? '',
        'postalCode': existing?.draft.postalCode ?? '',
        'city': existing?.draft.city ?? '',
        'country': existing?.draft.countryCode ?? '',
        'vat': existing?.draft.vatId ?? '',
        'legal': existing?.draft.legalId ?? '',
        'email': existing?.draft.email ?? '',
        'phone': existing?.draft.phone ?? '',
      });

  final BillingParty? existing;
  final bool canSetCapacity;
  final FormControllers fields;
  String _subdivision;
  String? _regionError;
  String? capacity;
  bool _capacityChanged = false;

  /// Whether the editor offers how the customer usually pays.
  final bool canSetPaymentMethod;

  /// How the customer usually pays, as chosen; null: none.
  PaymentMethod? paymentMethod;
  bool _paymentMethodChanged = false;
  final _attempt = BillingCustomerCreateAttempt();

  BillingPartyDraft read() => BillingPartyDraft(
    courtesy: fields.text('courtesy'),
    firstName: fields.text('firstName'),
    lastName: fields.text('lastName'),
    company: fields.text('company'),
    street: fields.text('street'),
    postalCode: fields.text('postalCode'),
    city: fields.text('city'),
    countryCode: fields.text('country'),
    vatId: fields.text('vat'),
    legalId: fields.text('legal'),
    email: fields.text('email'),
    phone: fields.text('phone'),
    subdivision: _subdivision,
  );

  /// #4501 (FIN-10) -- why the region does not fit the country, once the country or the region was edited: a customer stored
  /// before its country asked for one keeps saving as it is.
  RegionRefusal? regionProblem() {
    final draft = read();
    final saved = existing?.draft;
    final edited = saved == null || draft.countryCode != saved.countryCode || draft.subdivision != saved.subdivision;
    return edited ? postalLayoutOf(draft.countryCode.trim().toUpperCase()).regionRefusal(draft.subdivision) : null;
  }

  /// #4639 -- told when the server says the record changed or is gone: whoever
  /// opened the sheet reads the customers again, so opening it again shows
  /// the current record, not the one that was refused.
  final VoidCallback? onStale;

  /// Sends the draft; null when saved, else the sentence to show.
  Future<String?> submit(
    AppLocalizations l10n,
    BillingCustomerCommands commands,
    String workspaceId,
  ) async {
    final stated = canSetCapacity && _capacityChanged ? capacity : null;
    final saved = existing;
    final outcome = saved == null
        ? await commands.create(workspaceId, read(), capacity: stated, attempt: _attempt)
        : await commands.save(workspaceId, saved, read(), capacity: stated);
    if (outcome case CommandRefused(
      refusal: Refusal(
        cause: BillingCustomerRefusal(kind: BillingCustomerRefusalKind.stale || BillingCustomerRefusalKind.unknownCustomer),
      ),
    )) {
      onStale?.call();
    }
    // the usual method is its own command: sent once the identity is saved, for the customer it was saved as
    if (outcome case CommandDone(value: final subjectId) when canSetPaymentMethod && _paymentMethodChanged) {
      final method = await commands.setPaymentMethod(workspaceId, subjectId, paymentMethod);
      if (method is! CommandDone) return l10n.billingCustomerPaymentMethodNotSaved;
      _paymentMethodChanged = false;
    }
    return switch (outcome) {
      CommandDone() => null,
      CommandRefused(refusal: Refusal(cause: BillingDraftInvalid())) =>
        l10n.billingCustomerNameNeeded,
      CommandRefused(refusal: Refusal(cause: final BillingCustomerRefusal r)) =>
        _refusalText(l10n, r.kind),
      _ => l10n.billingCustomerSaveFailed,
    };
  }

  List<Widget> widgets(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) => [
    ..._name(l10n),
    const FormGap(),
    ..._address(l10n, refresh),
    const FormGap(),
    ..._tax(l10n),
    const FormGap(),
    ..._contact(l10n),
    if (canSetCapacity) ..._capacityChoice(context, l10n, refresh),
    if (canSetPaymentMethod) ..._paymentMethodChoice(context, l10n, refresh),
  ];

  /// How the customer usually pays: a method of the app's list, or none. A new order of the customer takes it.
  List<Widget> _paymentMethodChoice(BuildContext context, AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('billing-customer-payment-method'),
      label: l10n.billingCustomerPaymentMethod,
      value: paymentMethod?.wireName ?? '',
      items: [
        ('', l10n.orderPaymentMethodNone),
        for (final method in PaymentMethod.displayOrder) (method.wireName, paymentMethodLabel(l10n, method)),
      ],
      itemKey: (wire) => ValueKey('billing-customer-payment-method-${wire.isEmpty ? 'none' : wire}'),
      helper: l10n.billingCustomerPaymentMethodHelper,
      onChanged: (chosen) {
        paymentMethod = PaymentMethod.fromWire(chosen);
        _paymentMethodChanged = true;
        refresh();
      },
    ),
  ];

  List<Widget> _name(AppLocalizations l10n) => [
    AppTextField(
      key: const ValueKey('billing-customer-company'),
      controller: fields['company'],
      fieldKey: 'company',
      label: l10n.billingCustomerCompany,
      autofillHints: const [AutofillHints.organizationName],
    ),
    const FormGap.small(),
    FieldPair(
      labels: (l10n.billingCustomerCourtesy, l10n.personalInfoFirstName),
      secondFlex: 2,
      first: AppTextField(
        key: const ValueKey('billing-customer-courtesy'),
        controller: fields['courtesy'],
        label: l10n.billingCustomerCourtesy,
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-first-name'),
        controller: fields['firstName'],
        label: l10n.personalInfoFirstName,
        autofillHints: const [AutofillHints.givenName],
      ),
    ),
    const FormGap.small(),
    AppTextField(
      key: const ValueKey('billing-customer-last-name'),
      controller: fields['lastName'],
      label: l10n.billingCustomerLastName,
      autofillHints: const [AutofillHints.familyName],
    ),
  ];

  List<Widget> _address(AppLocalizations l10n, VoidCallback refresh) => [
    AppTextField(
      key: const ValueKey('billing-customer-street'),
      controller: fields['street'],
      label: l10n.billingCustomerStreet,
      autofillHints: const [AutofillHints.fullStreetAddress],
    ),
    const FormGap.small(),
    FieldPair(
      labels: (l10n.personalInfoPostalCode, l10n.billingCustomerCity),
      firstFlex: 2,
      secondFlex: 3,
      first: AppTextField(
        key: const ValueKey('billing-customer-postal-code'),
        controller: fields['postalCode'],
        label: l10n.personalInfoPostalCode,
        autofillHints: const [AutofillHints.postalCode],
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-city'),
        controller: fields['city'],
        label: l10n.billingCustomerCity,
        autofillHints: const [AutofillHints.addressCity],
      ),
    ),
    const FormGap.small(),
    CountryField(
      controller: fields['country'],
      fieldKey: 'country',
      textKey: const ValueKey('billing-customer-country'),
      label: l10n.billingCustomerCountry,
      list: CountryList.postal, // #4536: a customer anywhere
      // the region is asked again for the country now chosen: one that country has no place for is dropped
      onChanged: (code) {
        if (postalLayoutOf(code.trim().toUpperCase()).regionRefusal(_subdivision) != null) _subdivision = '';
        _regionError = null;
        refresh();
      },
    ),
    if (fields.text('country').trim().isNotEmpty)
      AddressRegionField(
      key: ValueKey('billing-customer-region-${fields.text('country').trim().toUpperCase()}'),
      fieldKey: 'billing-customer-region',
      country: fields.text('country').trim().toUpperCase(),
      value: _subdivision,
      error: _regionError,
      onChanged: (v) {
        _subdivision = v;
        _regionError = null;
        refresh();
      },
    ),
  ];

  List<Widget> _tax(AppLocalizations l10n) => [
    FieldPair(
      labels: (l10n.billingCustomerVatId, l10n.billingCustomerLegalId),
      first: AppTextField(
        controller: fields['vat'],
        fieldKey: 'vat',
        label: l10n.billingCustomerVatId,
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-legal-id'),
        controller: fields['legal'],
        label: l10n.billingCustomerLegalId,
      ),
    ),
  ];

  List<Widget> _contact(AppLocalizations l10n) => [
    FieldPair(
      labels: (l10n.billingCustomerEmail, l10n.billingCustomerPhone),
      first: AppTextField(
        controller: fields['email'],
        fieldKey: 'email',
        label: l10n.billingCustomerEmail,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-phone'),
        controller: fields['phone'],
        label: l10n.billingCustomerPhone,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
      ),
    ),
  ];

  /// The business/person choice, a menu (a choice nobody has to re-state when
  /// they only edit an address).
  List<Widget> _capacityChoice(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) {
    String name(String? value) => switch (CustomerCapacity.fromWire(value)) {
      CustomerCapacity.business => l10n.billingCustomerBusiness,
      CustomerCapacity.consumer => l10n.billingCustomerConsumer,
      null => l10n.billingCustomerUnstated,
    };
    return [
      const FormGap(),
      // #4643 -- the kit's choice control, never a menu over a decorator
      AppDropdownField<String>(
        key: const ValueKey('billing-customer-capacity'),
        label: l10n.billingCustomerCapacity,
        value: capacity ?? '',
        items: [for (final v in const ['business', 'consumer', '']) (v, name(v.isEmpty ? null : v))],
        onChanged: (chosen) {
          capacity = (chosen == null || chosen.isEmpty) ? null : chosen;
          _capacityChanged = true;
          refresh();
        },
      ),
      const FormGap.small(),
      Text(
        l10n.billingCustomerCapacityHelper,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }
}


String _problemText(AppLocalizations l10n, BillingPartyProblem problem) =>
    switch (problem) {
      BillingPartyProblem.nameMissing => l10n.billingCustomerNameNeeded,
      BillingPartyProblem.countryInvalid => l10n.billingCustomerCountryInvalid,
      BillingPartyProblem.vatIdInvalid => l10n.billingCustomerVatInvalid,
      BillingPartyProblem.emailInvalid => l10n.billingCustomerEmailInvalid,
    };

String _refusalText(AppLocalizations l10n, BillingCustomerRefusalKind kind) =>
    switch (kind) {
      BillingCustomerRefusalKind.stale => l10n.billingCustomerStale,
      BillingCustomerRefusalKind.notAllowed => l10n.billingCustomerNotAllowed,
      BillingCustomerRefusalKind.unknownCustomer => l10n.billingCustomerGone,
      BillingCustomerRefusalKind.nameNeeded => l10n.billingCustomerNameNeeded,
      BillingCustomerRefusalKind.other => l10n.billingCustomerSaveFailed,
    };
