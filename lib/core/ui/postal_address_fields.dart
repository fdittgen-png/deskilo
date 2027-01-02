// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The postal part of a form: street, postal code and city, the country chosen from its list and the region that
// country asks for. A business (party_fields.dart) and each other address of a customer draw it, so an address is
// asked one way.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../jurisdiction/address_region_draft.dart';
import '../jurisdiction/installed_postal_layouts.dart';
import '../parties/party_number_doubts.dart';
import '../parties/party_values.dart';
import 'address_region_field.dart';
import 'country_field.dart';
import 'form_kit.dart';
import 'kit/field_pair.dart';
import 'party_number_check.dart';

/// The widget keys of an address's controls, which the tests and the task recorder drive. [region] is also the field
/// key its problem is reported under.
typedef PostalAddressKeys = ({String street, String postalCode, String city, String country, String region});

/// What a form adds to the fields of a shared part, each by the field's key.
class FieldExtras {
  const FieldExtras({this.enabled = true, this.errors = const {}, this.helper, this.limits = const {}, this.within});

  final bool enabled;

  /// Problems shown under their fields by a form that keeps them itself; any other form reports them through
  /// [FormErrorsScope].
  final FieldErrors errors;

  /// The line under a field, or null for none.
  final String? Function(String key)? helper;

  /// How many characters the store takes.
  final Map<String, int> limits;

  /// What a form puts around the field of a key, or null for the field alone.
  final Widget Function(String key, Widget field)? within;

  /// [field] of [key] in what the form puts around it.
  Widget place(String key, Widget field) => within?.call(key, field) ?? field;
}

/// The postal fields of one address being entered, over the controllers of [fields] that [texts] names.
class PostalAddressFields {
  PostalAddressFields(this.fields, {required this.keys, required this.start, this.list = CountryList.postal})
    : _region = AddressRegionDraft(country: start.country, region: start.subdivision);

  static const street = 'street';
  static const postalCode = 'postalCode';
  static const city = 'city';
  static const country = 'country';

  /// The first texts of the postal controllers, for the form that owns [fields].
  static Map<String, String> texts(PostalAddress address) => {
    street: address.street,
    postalCode: address.postalCode,
    city: address.city,
    country: address.country,
  };

  final FormControllers fields;
  final PostalAddressKeys keys;

  /// The address the form opened with, which an edit is judged against.
  final PostalAddress start;

  /// Which countries are offered.
  final CountryList list;

  /// The country as settled, and the region chosen for it.
  AddressRegionDraft _region;

  /// The address as entered.
  PostalAddress read() => (
    street: fields.text(street),
    postalCode: fields.text(postalCode),
    city: fields.text(city),
    country: fields.text(country),
    subdivision: _region.regionOf(fields.text(country)),
  );

  /// Puts [address] into the fields, its region with it.
  void fill(PostalAddress address) {
    _region = AddressRegionDraft(country: address.country, region: address.subdivision);
    texts(address).forEach((key, text) => fields[key].text = text);
  }

  /// Why the region does not fit the country, by the region's field key. Only once the address was edited: one stored
  /// before its country asked for a region keeps saving as it is, and so does a new one that only holds the country it
  /// started with.
  FieldErrors problems(AppLocalizations l10n) {
    final now = read();
    final refusal = now == start ? null : postalLayoutOf(now.country.trim().toUpperCase()).regionRefusal(now.subdivision);
    if (refusal == null) {
      _region.problem = null;
      return const {};
    }
    final said = regionRefusalText(l10n, refusal);
    // Save may be pressed while the country has the focus: its region field shows with the reason
    _region
      ..settle(now.country)
      ..problem = said;
    return {keys.region: said};
  }

  /// The fields, in the order an address is asked; [refresh] redraws the form after a choice.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {FieldExtras extras = const FieldExtras()}) => [
    _text(keys.street, street, l10n.billingCustomerStreet, extras, AutofillHints.fullStreetAddress),
    const FormGap.small(),
    FieldPair(
      labels: (l10n.personalInfoPostalCode, l10n.billingCustomerCity),
      minRoom: FieldPairMetrics.pairMinWidth,
      firstFlex: 2,
      secondFlex: 3,
      first: PartyNumberCheck(
        number: fields[postalCode],
        besides: [fields[country]],
        doubtOf: (code, _) => postalCodeDoubt(code, country: fields.text(country)),
        child: _text(keys.postalCode, postalCode, l10n.personalInfoPostalCode, extras, AutofillHints.postalCode),
      ),
      second: _text(keys.city, city, l10n.billingCustomerCity, extras, AutofillHints.addressCity),
    ),
    const FormGap.small(),
    extras.place(country, CountryField(
      controller: fields[country],
      fieldKey: country,
      textKey: ValueKey(keys.country),
      list: list,
      helper: extras.helper?.call(country),
      error: extras.errors[country],
      enabled: extras.enabled,
      onSettled: (code) {
        final before = _region.country;
        _region.settle(code);
        // leaving the field as it was is no change of the form
        if (_region.country != before) refresh();
      },
    )),
    const FormGap.small(),
    AddressRegionField(
      key: ValueKey('${keys.region}-${_region.country}'),
      fieldKey: keys.region,
      country: _region.country,
      value: _region.region,
      error: _region.problem,
      enabled: extras.enabled,
      onChanged: (v) {
        _region.choose(v);
        refresh();
      },
    ),
  ];

  /// One text field of the address.
  Widget _text(String widgetKey, String key, String label, FieldExtras extras, String autofill) => extras.place(key, AppTextField(
    key: ValueKey(widgetKey),
    controller: fields[key],
    fieldKey: key,
    label: label,
    helper: extras.helper?.call(key),
    error: extras.errors[key],
    enabled: extras.enabled,
    maxLength: extras.limits[key],
    autofillHints: [autofill],
  ));
}
