// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3563 -- the country field of a form: a lookup over the app's catalogue,
// each option "France · FR" in the reader's language; the controller keeps
// the ISO code. #4536: an address of a party (a supplier, a customer) names
// any country of the postal reference; the business's own country and its
// sites keep the operating catalogue. A VAT filing profile names a country
// whose filing this build installs.
import 'package:flutter/material.dart';

import '../country/country_catalog.dart';
import '../country/postal_geography.dart';
import '../i18n/country_names.dart';
import '../jurisdiction/installed_vat_filings.dart';
import '../l10n/context_l10n.dart';
import '../text/collation.dart';
import 'master_data_field.dart';

/// Which countries a field offers.
enum CountryList {
  /// The countries a workspace can be created in ([CountryCatalog]): the
  /// business's own country and its sites.
  operating,

  /// Any country an address may name ([PostalGeography]): a supplier, a
  /// customer, the country a charge was paid in.
  postal,

  /// The countries whose VAT filing this build installs
  /// ([installedVatFilings]): the country of a VAT filing profile. A country
  /// without a filing is not offered, so it cannot be picked and refused
  /// afterwards.
  filing,
}

/// The codes [list] holds, in the order its source lists them.
Iterable<String> _codes(CountryList list) => switch (list) {
  CountryList.operating => CountryCatalog.countries.map((c) => c.code),
  CountryList.postal => PostalGeography.countries.map((c) => c.code),
  CountryList.filing => installedVatFilings.map((f) => f.descriptor.country),
};

/// Every country of [list], named in the reader's language.
List<MasterDataOption> _countryOptions(BuildContext context, CountryList list) {
  final l10n = context.l10n;
  return [
    for (final code in _codes(list))
      MasterDataOption(code: code, name: localizedCountryName(l10n, code)),
  ]..sort((a, b) => compareNames(a.name, b.name));
}

/// An empty country is not an error (the field is optional); a code is one
/// when it is not in [list] (case-insensitive).
bool isKnownOrEmptyCountry(
  String code, {
  CountryList list = CountryList.operating,
}) {
  final c = code.trim().toUpperCase();
  return c.isEmpty || _codes(list).contains(c);
}

/// The one input a person gives a country with: a lookup over [list], each
/// option "France · FR" in the reader's language, the ISO code kept in
/// [controller]. Its label is always "Country"; a form that has to say whose
/// country it is says so in [helper]. Every form that asks for a country uses it (the telephone
/// prefix has its own field); a value already stored and absent from the
/// list stays shown as stored, with its error, until another is picked.
class CountryField extends StatelessWidget {
  const CountryField({
    super.key,
    required this.controller,
    this.fieldKey,
    this.textKey,
    this.focusNode,
    this.helper,
    this.error,
    this.enabled = true,
    this.onChanged,
    this.onPicked,
    this.onSettled,
    this.list = CountryList.operating,
  });

  final TextEditingController controller;
  final String? fieldKey;
  final Key? textKey;
  final FocusNode? focusNode;
  final String? helper;
  final String? error;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  /// Called with the code once the person settles on a country of [list]:
  /// see [MasterDataField.onPicked]. A form that re-defaults other fields
  /// from the country, or asks before a change, listens here.
  final ValueChanged<String>? onPicked;

  /// Called with what the field holds each time it comes to rest: see
  /// [MasterDataField.onSettled]. A form that asks for the region of the
  /// country listens here.
  final ValueChanged<String>? onSettled;
  final CountryList list;

  @override
  Widget build(BuildContext context) => MasterDataField(
    controller: controller,
    label: context.l10n.workspaceCountryLabel,
    options: _countryOptions(context, list),
    fieldKey: fieldKey,
    textKey: textKey,
    focusNode: focusNode,
    helper: helper,
    error: error,
    enabled: enabled,
    onChanged: onChanged,
    onPicked: onPicked,
    onSettled: onSettled,
  );
}
