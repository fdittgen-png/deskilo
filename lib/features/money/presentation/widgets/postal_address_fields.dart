// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The postal part of a customer's form: street, postal code and city, the country
// chosen from its list and the region that country asks for. The customer's own
// identity and each of its other addresses draw it, so an address is asked one way.
import 'package:flutter/material.dart';

import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/ui/address_region_field.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';

/// The country and the region of an address as it was read.
typedef PostalRegion = ({String country, String subdivision});

/// The postal fields of one address being entered, over the controllers `street`, `postalCode`, `city` and `country` of
/// [fields]. [prefix] starts the keys of its controls.
class PostalAddressFields {
  PostalAddressFields(this.fields, {required this.prefix, this.saved}) : subdivision = saved?.subdivision ?? '';

  final FormControllers fields;
  final String prefix;

  /// What an edit of the region is judged against; null for a new address.
  final PostalRegion? saved;

  /// The region's code as chosen, or '' for none.
  String subdivision;

  /// The region's problem as last checked, shown under the region.
  String? _regionError;

  String get _country => fields.text('country').trim().toUpperCase();

  /// The field key under which the region's problem is shown.
  String get _regionKey => '$prefix-region';

  /// Why the region does not fit the country, by the region's field key. Only once the country or the region was edited:
  /// an address stored before its country asked for a region keeps saving as it is.
  FieldErrors problems(AppLocalizations l10n) {
    final before = saved;
    final edited = before == null || fields.text('country') != before.country || subdivision != before.subdivision;
    final refusal = edited ? postalLayoutOf(_country).regionRefusal(subdivision) : null;
    _regionError = refusal == null ? null : regionRefusalText(l10n, refusal);
    return {_regionKey: ?_regionError};
  }

  /// The fields, in the order an address is asked; [refresh] redraws the form after a choice.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback refresh, {bool enabled = true}) => [
    AppTextField(
      key: ValueKey('$prefix-street'),
      controller: fields['street'],
      fieldKey: 'street',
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
        controller: fields['postalCode'],
        fieldKey: 'postalCode',
        label: l10n.personalInfoPostalCode,
        enabled: enabled,
        autofillHints: const [AutofillHints.postalCode],
      ),
      second: AppTextField(
        key: ValueKey('$prefix-city'),
        controller: fields['city'],
        fieldKey: 'city',
        label: l10n.billingCustomerCity,
        enabled: enabled,
        autofillHints: const [AutofillHints.addressCity],
      ),
    ),
    const FormGap.small(),
    CountryField(
      controller: fields['country'],
      fieldKey: 'country',
      textKey: ValueKey('$prefix-country'),
      label: l10n.billingCustomerCountry,
      list: CountryList.postal, // a customer anywhere
      // the region is asked again for the country now chosen: one that country has no place for is dropped
      onChanged: (code) {
        if (postalLayoutOf(code.trim().toUpperCase()).regionRefusal(subdivision) != null) subdivision = '';
        _regionError = null;
        refresh();
      },
    ),
    if (_country.isNotEmpty)
      AddressRegionField(
        key: ValueKey('$prefix-region-$_country'),
        fieldKey: _regionKey,
        country: _country,
        value: subdivision,
        error: _regionError,
        onChanged: (v) {
          subdivision = v;
          _regionError = null;
          refresh();
        },
      ),
  ];
}
