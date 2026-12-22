// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The postal part of a customer's form: street, postal code and city, the country
// chosen from its list and the region that country asks for. The customer's own
// identity and each of its other addresses draw it, so an address is asked one way.
import 'package:flutter/material.dart';

import '../../../../core/jurisdiction/address_region_draft.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/ui/address_region_field.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';

/// The country and the region of an address as it was read.
typedef PostalRegion = ({String country, String subdivision});

/// The postal fields of one address being entered, over the controllers of [fields] that [texts] names. [prefix] starts the
/// keys of its controls.
class PostalAddressFields {
  PostalAddressFields(this.fields, {required this.prefix, this.saved})
    : _region = AddressRegionDraft(country: saved?.country ?? '', region: saved?.subdivision ?? '');

  static const _street = 'street';
  static const _postalCode = 'postalCode';
  static const _city = 'city';
  static const _countryField = 'country';

  /// The first texts of the postal controllers, for the form that owns [fields].
  static Map<String, String> texts({
    required String street,
    required String postalCode,
    required String city,
    required String country,
  }) => {_street: street, _postalCode: postalCode, _city: city, _countryField: country};

  final FormControllers fields;
  final String prefix;

  /// What an edit of the region is judged against; null for a new address.
  final PostalRegion? saved;

  /// The country as settled, and the region chosen for it.
  final AddressRegionDraft _region;

  /// The code of the region the entered country has, or '' for none.
  String get subdivision => _region.regionOf(country);

  String get street => fields.text(_street);
  String get postalCode => fields.text(_postalCode);
  String get city => fields.text(_city);

  /// The country as entered: a code of the postal list, or empty.
  String get country => fields.text(_countryField);

  /// The field key under which the region's problem is shown.
  String get _regionKey => '$prefix-region';

  /// Why the region does not fit the country, by the region's field key. Only once the country or the region was edited:
  /// an address stored before its country asked for a region keeps saving as it is.
  FieldErrors problems(AppLocalizations l10n) {
    final before = saved;
    final edited = before == null || country != before.country || subdivision != before.subdivision;
    final refusal = edited ? postalLayoutOf(country.trim().toUpperCase()).regionRefusal(subdivision) : null;
    _region.problem = refusal == null ? null : regionRefusalText(l10n, refusal);
    return {_regionKey: ?_region.problem};
  }

  /// The fields, in the order an address is asked; [refresh] redraws the form after a choice.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {bool enabled = true}) => [
    AppTextField(
      key: ValueKey('$prefix-street'),
      controller: fields[_street],
      fieldKey: _street,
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
        key: ValueKey('$prefix-postal-code'),
        controller: fields[_postalCode],
        fieldKey: _postalCode,
        label: l10n.personalInfoPostalCode,
        enabled: enabled,
        autofillHints: const [AutofillHints.postalCode],
      ),
      second: AppTextField(
        key: ValueKey('$prefix-city'),
        controller: fields[_city],
        fieldKey: _city,
        label: l10n.billingCustomerCity,
        enabled: enabled,
        autofillHints: const [AutofillHints.addressCity],
      ),
    ),
    const FormGap.small(),
    CountryField(
      controller: fields[_countryField],
      fieldKey: _countryField,
      textKey: ValueKey('$prefix-country'),
      list: CountryList.postal, // a customer anywhere
      onSettled: (code) {
        _region.settle(code);
        refresh();
      },
    ),
    AddressRegionField(
      key: ValueKey('$prefix-region-${_region.country}'),
      fieldKey: _regionKey,
      country: _region.country,
      value: _region.region,
      error: _region.problem,
      onChanged: (v) {
        _region.choose(v);
        refresh();
      },
    ),
  ];
}
