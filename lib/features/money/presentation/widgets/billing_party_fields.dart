// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one form of a billing customer's identity: the name or company it is billed under, the postal identity, the tax
// numbers and a contact for the invoice. The customer sheet draws it, and so does an order whose customer is met once
// and entered on the order itself, so the two ask the same questions with the same keys and say the same problems.
import 'package:flutter/material.dart';

import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/ui/address_region_field.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';

/// The field key under which the region's problem is shown.
const billingPartyRegionKey = 'billing-customer-region';

/// The fields of one billing party being entered: their controllers, the region chosen and the region's problem.
class BillingPartyFields {
  /// Fields filled from [from], or empty for a new party.
  BillingPartyFields([BillingPartyDraft? from])
    : _saved = from,
      _subdivision = from?.subdivision ?? '',
      fields = FormControllers({
        'courtesy': from?.courtesy ?? '',
        'firstName': from?.firstName ?? '',
        'lastName': from?.lastName ?? '',
        'company': from?.company ?? '',
        'street': from?.street ?? '',
        'postalCode': from?.postalCode ?? '',
        'city': from?.city ?? '',
        'country': from?.countryCode ?? '',
        'vat': from?.vatId ?? '',
        'legal': from?.legalId ?? '',
        'email': from?.email ?? '',
        'phone': from?.phone ?? '',
      });

  /// The party as it was read, against which an edit of the region is judged.
  final BillingPartyDraft? _saved;
  final FormControllers fields;
  String _subdivision;

  /// The region's problem as last checked, shown under the region.
  String? regionError;

  /// The party as entered.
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

  /// Why the region does not fit the country, once the country or the region was edited: a party stored before its
  /// country asked for one keeps saving as it is.
  RegionRefusal? regionProblem() {
    final draft = read();
    final saved = _saved;
    final edited = saved == null || draft.countryCode != saved.countryCode || draft.subdivision != saved.subdivision;
    return edited ? postalLayoutOf(draft.countryCode.trim().toUpperCase()).regionRefusal(draft.subdivision) : null;
  }

  /// Every problem of the party, by the key of the field it is shown under, in the words of the customer form: the
  /// pure rules of [validateBillingParty] and the region's fit.
  FieldErrors problems(AppLocalizations l10n) {
    final region = regionProblem();
    regionError = region == null ? null : regionRefusalText(l10n, region);
    return {
      for (final e in validateBillingParty(read()).entries) e.key: billingPartyProblemText(l10n, e.value),
      billingPartyRegionKey: ?regionError,
    };
  }

  /// The fields, in the order the customer form asks them; [refresh] redraws the form after a choice.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {bool enabled = true}) => [
    ..._name(l10n, enabled),
    const FormGap(),
    ..._address(l10n, refresh, enabled),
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

  List<Widget> _address(AppLocalizations l10n, VoidCallback refresh, bool enabled) => [
    AppTextField(
      key: const ValueKey('billing-customer-street'),
      controller: fields['street'],
      label: l10n.billingCustomerStreet,
      enabled: enabled,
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
        enabled: enabled,
        autofillHints: const [AutofillHints.postalCode],
      ),
      second: AppTextField(
        key: const ValueKey('billing-customer-city'),
        controller: fields['city'],
        label: l10n.billingCustomerCity,
        enabled: enabled,
        autofillHints: const [AutofillHints.addressCity],
      ),
    ),
    const FormGap.small(),
    CountryField(
      controller: fields['country'],
      fieldKey: 'country',
      textKey: const ValueKey('billing-customer-country'),
      label: l10n.billingCustomerCountry,
      list: CountryList.postal, // a customer anywhere
      // the region is asked again for the country now chosen: one that country has no place for is dropped
      onChanged: (code) {
        if (postalLayoutOf(code.trim().toUpperCase()).regionRefusal(_subdivision) != null) _subdivision = '';
        regionError = null;
        refresh();
      },
    ),
    if (fields.text('country').trim().isNotEmpty)
      AddressRegionField(
        key: ValueKey('billing-customer-region-${fields.text('country').trim().toUpperCase()}'),
        fieldKey: billingPartyRegionKey,
        country: fields.text('country').trim().toUpperCase(),
        value: _subdivision,
        error: regionError,
        onChanged: (v) {
          _subdivision = v;
          regionError = null;
          refresh();
        },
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
String billingPartyProblemText(AppLocalizations l10n, BillingPartyProblem problem) => switch (problem) {
  BillingPartyProblem.nameMissing => l10n.billingCustomerNameNeeded,
  BillingPartyProblem.countryInvalid => l10n.billingCustomerCountryInvalid,
  BillingPartyProblem.vatIdInvalid => l10n.billingCustomerVatInvalid,
  BillingPartyProblem.emailInvalid => l10n.billingCustomerEmailInvalid,
};
