// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one form of a billing customer's identity: the part every business is entered in (core's party_fields.dart), then
// what only a customer has, a person's name and a registration number. The customer sheet draws it, and so does an order
// whose customer is met once and entered on the order itself, so the two ask the same questions with the same keys and
// say the same problems.
import 'package:flutter/material.dart';

import '../../../../core/parties/party_number_doubts.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/people/already_here.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../core/ui/party_fields.dart';
import '../../../../core/ui/party_number_check.dart';
import '../../../../core/ui/postal_address_fields.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import 'party_lookup.dart';

/// The fields of one billing party being entered: their controllers and the region chosen.
class BillingPartyFields {
  /// The name of the field of the registration number.
  static const _legal = 'legal';

  /// Fields filled from [from], or those of a new party, which starts in [homeCountry], the business's own.
  BillingPartyFields([BillingPartyDraft? from, String homeCountry = ''])
    : this._(from, from == null ? PartyValues.startingIn(homeCountry) : _valuesOf(from));

  BillingPartyFields._(BillingPartyDraft? from, this._start)
    : fields = FormControllers({
        ...PartyFields.texts(_start),
        'courtesy': from?.courtesy ?? '',
        'firstName': from?.firstName ?? '',
        'lastName': from?.lastName ?? '',
        _legal: from?.legalId ?? '',
        'email': from?.email ?? '',
        'phone': from?.phone ?? '',
      });

  /// The business the form opened with.
  final PartyValues _start;
  final FormControllers fields;

  /// The part every business is entered in.
  late final _party = PartyFields(
    fields,
    keys: (
      vat: 'billing-customer-vat',
      name: 'billing-customer-company',
      address: (
        street: 'billing-customer-street',
        postalCode: 'billing-customer-postal-code',
        city: 'billing-customer-city',
        country: 'billing-customer-country',
        region: 'billing-customer-region',
      ),
    ),
    start: _start,
    registrationKey: _legal,
  );

  /// What the EU VAT register filled in, once it was offered.
  late final _lookup = PartyLookup(_party);

  /// What [from] says of a business: everything but the person and the contact.
  static PartyValues _valuesOf(BillingPartyDraft from) => PartyValues(
    name: from.company,
    vatId: from.vatId,
    address: (
      street: from.street,
      postalCode: from.postalCode,
      city: from.city,
      country: from.countryCode,
      subdivision: from.subdivision,
    ),
  );

  /// The party as entered.
  BillingPartyDraft read() {
    final party = _party.read();
    return BillingPartyDraft(
      courtesy: fields.text('courtesy'),
      firstName: fields.text('firstName'),
      lastName: fields.text('lastName'),
      company: party.name,
      street: party.address.street,
      postalCode: party.address.postalCode,
      city: party.address.city,
      countryCode: party.address.country,
      vatId: party.vatId,
      legalId: fields.text('legal'),
      email: fields.text('email'),
      phone: fields.text('phone'),
      subdivision: party.address.subdivision,
    );
  }

  /// Every problem of the party, by the key of the field it is shown under, in the words of the customer form: the
  /// pure rules of [validateBillingParty] and the region's fit.
  FieldErrors problems(AppLocalizations l10n) => {
    for (final e in validateBillingParty(read()).entries) _fieldOf(e.key): _problemText(l10n, e.value),
    ..._party.problems(l10n),
  };

  /// The field that shows a problem [validateBillingParty] reports under [key]: a missing name, of a company or of a
  /// person, stands under the company, which every form asks for.
  static String _fieldOf(String key) => key == billingPartyNameProblem ? PartyFields.name : key;

  /// The fields, in the order the customer form asks them; [refresh] redraws the form after a choice. [here] says under a
  /// field who is here already. With
  /// [lookupWorkspaceId], the EU VAT register is offered for that business.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {bool enabled = true, String? lookupWorkspaceId, AlreadyHere? here}) => [
    ..._party.widgets(
      l10n,
      refresh,
      extras: FieldExtras(
        enabled: enabled,
        helper: lookupWorkspaceId == null ? null : (key) => _lookup.helper(l10n, key),
      ),
      slots: PartySlots(
        belowVat: lookupWorkspaceId == null && here == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lookupWorkspaceId != null)
                    PartyFindButton(
                      buttonKey: const ValueKey('billing-customer-find-vat'),
                      onPressed: enabled
                          ? (context) => _lookup.ask(context, workspaceId: lookupWorkspaceId, redraw: refresh)
                          : null,
                    ),
                  if (here != null) AlreadyHereLines(here, reasons: const {'vat_id'}),
                ],
              ),
        review: lookupWorkspaceId == null ? null : _lookup.review,
        contact: [
          ..._contact(l10n, enabled),
          if (here != null) AlreadyHereLines(here, reasons: const {'email', 'phone'}),
        ],
      ),
    ),
    const FormGap(),
    ..._person(l10n, enabled),
    if (here != null) AlreadyHereLines(here, reasons: const {'name', 'name_postal_code'}),
    const FormGap(),
    PartyNumberCheck(
      number: fields[_legal],
      besides: [fields[PostalAddressFields.country]],
      doubtOf: (number, _) => registrationDoubt(number, country: fields.text(PostalAddressFields.country)),
      child: AppTextField(
        key: const ValueKey('billing-customer-legal-id'),
        controller: fields[_legal],
        label: l10n.billingCustomerLegalId,
        enabled: enabled,
      ),
    ),
    if (here != null) AlreadyHereLines(here, reasons: const {'legal_id'}),
  ];

  /// Releases the controllers.
  void dispose() => fields.dispose();

  /// The person billed, or the one to name at a company.
  List<Widget> _person(AppLocalizations l10n, bool enabled) => [
    FieldPair(
      labels: (l10n.billingCustomerCourtesy, l10n.personalInfoFirstName),
      minRoom: FieldPairMetrics.pairMinWidth,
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

  /// How to reach the customer about an invoice.
  List<Widget> _contact(AppLocalizations l10n, bool enabled) => [
    FieldPair(
      labels: (l10n.billingCustomerEmail, l10n.billingCustomerPhone),
      minRoom: FieldPairMetrics.pairMinWidth,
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
