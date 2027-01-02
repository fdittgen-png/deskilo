// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one part a business is entered in: its VAT number, name, address and contact, in that order and in the same
// words wherever a business is named. The forms of a customer, a supplier and a site draw it and add below it only
// what is theirs. It knows no feature: what a form can offer beside a field is handed in as a widget.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../parties/party_number_doubts.dart';
import '../parties/party_values.dart';
import 'country_field.dart';
import 'form_kit.dart';
import 'party_number_check.dart';
import 'postal_address_fields.dart';

/// The widget keys of a business's controls, which the tests and the task recorder drive.
typedef PartyKeys = ({String vat, String name, PostalAddressKeys address});

/// What a form puts between the fields of a business, each at a fixed place.
class PartySlots {
  const PartySlots({this.source, this.belowVat, this.review, this.contact = const []});

  /// Above the fields: where the business may be taken from.
  final Widget? source;

  /// Under the VAT number: the search that fills the rest from it, or what the number is for.
  final Widget? belowVat;

  /// What a search brought, above the fields it filled.
  final Widget? review;

  /// At the end: what the form's own record holds to reach the business.
  final List<Widget> contact;
}

/// The fields of one business being entered, over the controllers of [fields] that [texts] names.
class PartyFields {
  PartyFields(this.fields, {
    required this.keys,
    required PartyValues start,
    CountryList list = CountryList.postal,
    String? registrationKey,
  }) : _registration = registrationKey == null ? null : fields[registrationKey],
       _address = PostalAddressFields(fields, keys: keys.address, start: start.address, list: list);

  static const vat = 'vat';
  static const name = 'name';

  /// The first texts of the controllers, for the form that owns [fields].
  static Map<String, String> texts(PartyValues start) => {
    vat: start.vatId,
    name: start.name,
    ...PostalAddressFields.texts(start.address),
  };

  final FormControllers fields;
  final PartyKeys keys;
  final PostalAddressFields _address;

  /// Where the form holds the registration number of the business, which the VAT number is told against; null for a form
  /// that asks for none.
  final TextEditingController? _registration;

  /// The business as entered.
  PartyValues read() => PartyValues(name: fields.text(name), vatId: fields.text(vat), address: _address.read());

  /// Puts [values] into the fields, where they stay editable.
  void fill(PartyValues values) {
    fields[vat].text = values.vatId;
    fields[name].text = values.name;
    _address.fill(values.address);
  }

  /// What does not fit in the address, by field key. Whether the name is there is each form's own rule: a customer may
  /// be a person instead.
  FieldErrors problems(AppLocalizations l10n) => _address.problems(l10n);

  /// The fields, in the order every form asks them; [refresh] redraws the form after a choice.
  ///
  /// [slots] holds what the form adds between them. [nameLabel] is for a name that is not a company's; [asksVat] is false where the VAT number
  /// is kept elsewhere.
  List<Widget> widgets(
    AppLocalizations l10n,
    VoidCallback refresh, {
    FieldExtras extras = const FieldExtras(),
    PartySlots slots = const PartySlots(),
    String? nameLabel,
    bool asksVat = true,
  }) => [
    if (slots.source case final source?) ...[source, const FormGap()],
    if (asksVat) ...[
      PartyNumberCheck(
        number: fields[vat],
        besides: [?_registration, fields[PostalAddressFields.country]],
        doubtOf: (number, forms) => vatNumberDoubt(
          number,
          reference: forms,
          registration: _registration?.text ?? '',
          country: fields.text(PostalAddressFields.country),
        ),
        child: _text(keys.vat, vat, l10n.billingCustomerVatId, extras),
      ),
      if (slots.belowVat case final belowVat?) ...[const FormGap.small(), belowVat],
      const FormGap(),
    ],
    if (slots.review case final review?) ...[review, const FormGap()],
    _text(keys.name, name, nameLabel ?? l10n.billingCustomerCompany, extras, const [AutofillHints.organizationName]),
    const FormGap(),
    ..._address.widgets(l10n, refresh, extras: extras),
    if (slots.contact.isNotEmpty) ...[const FormGap(), ...slots.contact],
  ];

  /// One text field of the part.
  Widget _text(String widgetKey, String key, String label, FieldExtras extras, [List<String>? autofill]) => extras.place(key, AppTextField(
    key: ValueKey(widgetKey),
    controller: fields[key],
    fieldKey: key,
    label: label,
    helper: extras.helper?.call(key),
    error: extras.errors[key],
    enabled: extras.enabled,
    maxLength: extras.limits[key],
    autofillHints: autofill,
  ));
}
