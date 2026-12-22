// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one form of a billing customer's identity: the name or company it is billed under, the postal identity, the tax
// numbers and a contact for the invoice. The customer sheet draws it, and so does an order whose customer is met once
// and entered on the order itself, so the two ask the same questions with the same keys and say the same problems.
import 'package:flutter/material.dart';

import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import 'postal_address_fields.dart';

/// The fields of one billing party being entered: their controllers and the region chosen.
class BillingPartyFields {
  /// Fields filled from [from], or empty for a new party.
  BillingPartyFields([BillingPartyDraft? from])
    : _saved = from,
      fields = FormControllers({
        'courtesy': from?.courtesy ?? '',
        'firstName': from?.firstName ?? '',
        'lastName': from?.lastName ?? '',
        'company': from?.company ?? '',
        ...PostalAddressFields.texts(
          street: from?.street ?? '',
          postalCode: from?.postalCode ?? '',
          city: from?.city ?? '',
          country: from?.countryCode ?? '',
        ),
        'vat': from?.vatId ?? '',
        'legal': from?.legalId ?? '',
        'email': from?.email ?? '',
        'phone': from?.phone ?? '',
      });

  /// The party as it was read; null for a new one.
  final BillingPartyDraft? _saved;
  final FormControllers fields;

  /// Its postal part, with the region chosen.
  late final _address = PostalAddressFields(
    fields,
    prefix: 'billing-customer',
    saved: switch (_saved) {
      null => null,
      final saved => (country: saved.countryCode, subdivision: saved.subdivision),
    },
  );

  /// The party as entered.
  BillingPartyDraft read() => BillingPartyDraft(
    courtesy: fields.text('courtesy'),
    firstName: fields.text('firstName'),
    lastName: fields.text('lastName'),
    company: fields.text('company'),
    street: _address.street,
    postalCode: _address.postalCode,
    city: _address.city,
    countryCode: _address.country,
    vatId: fields.text('vat'),
    legalId: fields.text('legal'),
    email: fields.text('email'),
    phone: fields.text('phone'),
    subdivision: _address.subdivision,
  );

  /// Every problem of the party, by the key of the field it is shown under, in the words of the customer form: the
  /// pure rules of [validateBillingParty] and the region's fit.
  FieldErrors problems(AppLocalizations l10n) => {
    for (final e in validateBillingParty(read()).entries) e.key: _problemText(l10n, e.value),
    ..._address.problems(l10n),
  };

  /// The fields, in the order the customer form asks them; [refresh] redraws the form after a choice.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {bool enabled = true}) => [
    ..._name(l10n, enabled),
    const FormGap(),
    ..._address.widgets(l10n, refresh, enabled: enabled),
    const FormGap(),
    ..._tax(l10n, enabled),
    const FormGap(),
    ..._contact(l10n, enabled),
  ];

  /// Releases the controllers.
  void dispose() => fields.dispose();

  List<Widget> _name(AppLocalizations l10n, bool enabled) => [
    AppTextField(
      key: const ValueKey('billing-customer-company'),
      controller: fields['company'],
      fieldKey: 'company',
      label: l10n.billingCustomerCompany,
      enabled: enabled,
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
        enabled: enabled,
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-first-name'),
        controller: fields['firstName'],
        label: l10n.personalInfoFirstName,
        enabled: enabled,
        autofillHints: const [AutofillHints.givenName],
      ),
    ),
    const FormGap.small(),
    AppTextField(
      key: const ValueKey('billing-customer-last-name'),
      controller: fields['lastName'],
      label: l10n.billingCustomerLastName,
      enabled: enabled,
      autofillHints: const [AutofillHints.familyName],
    ),
  ];

  List<Widget> _tax(AppLocalizations l10n, bool enabled) => [
    FieldPair(
      labels: (l10n.billingCustomerVatId, l10n.billingCustomerLegalId),
      first: AppTextField(
        controller: fields['vat'],
        fieldKey: 'vat',
        label: l10n.billingCustomerVatId,
        enabled: enabled,
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-legal-id'),
        controller: fields['legal'],
        label: l10n.billingCustomerLegalId,
        enabled: enabled,
      ),
    ),
  ];

  List<Widget> _contact(AppLocalizations l10n, bool enabled) => [
    FieldPair(
      labels: (l10n.billingCustomerEmail, l10n.billingCustomerPhone),
      first: AppTextField(
        key: const ValueKey('billing-customer-email'),
        controller: fields['email'],
        fieldKey: 'email',
        label: l10n.billingCustomerEmail,
        enabled: enabled,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-phone'),
        controller: fields['phone'],
        label: l10n.billingCustomerPhone,
        enabled: enabled,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
      ),
    ),
  ];
}

/// How a problem of a party is said under its field.
String _problemText(AppLocalizations l10n, BillingPartyProblem problem) => switch (problem) {
  BillingPartyProblem.nameMissing => l10n.billingCustomerNameNeeded,
  BillingPartyProblem.countryInvalid => l10n.billingCustomerCountryInvalid,
  BillingPartyProblem.vatIdInvalid => l10n.billingCustomerVatInvalid,
  BillingPartyProblem.emailInvalid => l10n.billingCustomerEmailInvalid,
};
