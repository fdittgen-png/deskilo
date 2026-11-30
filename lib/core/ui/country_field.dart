// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3563 -- the country field of a form: a lookup over the app's catalogue,
// each option "France · FR" in the reader's language; the controller keeps
// the ISO code. #4536: an address of a party (a supplier, a customer) names
// any country of the postal reference; the business's own country and its
// sites keep the operating catalogue.
import 'package:flutter/material.dart';

import '../country/country_catalog.dart';
import '../country/postal_geography.dart';
import '../i18n/country_names.dart';
import '../l10n/context_l10n.dart';
import '../text/collation.dart';
import 'master_data_field.dart';

/// #4536 -- which countries a field offers.
enum CountryList {
  /// The countries a workspace can be created in ([CountryCatalog]): the
  /// business's own country and its sites.
  operating,

  /// Any country an address may name ([PostalGeography]): a supplier, a
  /// customer, the country a charge was paid in.
  postal,
}

Iterable<String> _codes(CountryList list) => switch (list) {
  CountryList.operating => CountryCatalog.countries.map((c) => c.code),
  CountryList.postal => PostalGeography.countries.map((c) => c.code),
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

class CountryField extends StatelessWidget {
  const CountryField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.textKey,
    this.focusNode,
    this.helper,
    this.error,
    this.enabled = true,
    this.onChanged,
    this.list = CountryList.operating,
  });

  final TextEditingController controller;
  final String label;
  final String? fieldKey;
  final Key? textKey;
  final FocusNode? focusNode;
  final String? helper;
  final String? error;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final CountryList list;

  @override
  Widget build(BuildContext context) => MasterDataField(
    controller: controller,
    label: label,
    options: _countryOptions(context, list),
    fieldKey: fieldKey,
    textKey: textKey,
    focusNode: focusNode,
    helper: helper,
    error: error,
    enabled: enabled,
    onChanged: onChanged,
  );
}
