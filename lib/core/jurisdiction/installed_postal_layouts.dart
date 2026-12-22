// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3649 -- the postal layouts this build installs: a static list, compiled in,
// like the other capabilities. A country not listed is written with the
// default layout.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_ca/deskilo_jurisdiction_ca.dart';
import 'package:deskilo_jurisdiction_ch/deskilo_jurisdiction_ch.dart';
import 'package:deskilo_jurisdiction_de/deskilo_jurisdiction_de.dart';
import 'package:deskilo_jurisdiction_es/deskilo_jurisdiction_es.dart';
import 'package:deskilo_jurisdiction_fr/deskilo_jurisdiction_fr.dart';
import 'package:deskilo_jurisdiction_gb/deskilo_jurisdiction_gb.dart';
import 'package:deskilo_jurisdiction_ie/deskilo_jurisdiction_ie.dart';
import 'package:deskilo_jurisdiction_it/deskilo_jurisdiction_it.dart';
import 'package:deskilo_jurisdiction_pl/deskilo_jurisdiction_pl.dart';
import 'package:deskilo_jurisdiction_ro/deskilo_jurisdiction_ro.dart';
import 'package:deskilo_jurisdiction_us/deskilo_jurisdiction_us.dart';
import 'package:meta/meta.dart';

import '../country/postal_geography.dart';
import '../text/collation.dart';
import 'jurisdiction_resolver.dart';

/// Every installed postal layout.
@visibleForTesting
const List<PostalLayoutContribution> installedPostalLayouts = [
  CaPostalLayout(),
  ChPostalLayout(),
  DePostalLayout(),
  EsPostalLayout(),
  FrPostalLayout(),
  GbPostalLayout(),
  IePostalLayout(),
  ItPostalLayout(),
  PlPostalLayout(),
  RoPostalLayout(),
  UsPostalLayout(),
];

/// #5116 -- the countries an installed postal layout names: every national module installs one.
Set<String> get postalLayoutCountries => {for (final l in installedPostalLayouts) l.descriptor.country};

/// How an address in [country] is written below its street. #4536: the
/// region's list is the country's subdivisions of the reference
/// ([PostalGeography]); a country without rows keeps a free-text region.
PostalLayout postalLayoutOf(String country) {
  final layout =
      resolvePostalLayout(
        LegalContext(countryCode: country),
        installedPostalLayouts,
      )?.layout ??
      defaultPostalLayout;
  final region = layout.region;
  final names = PostalGeography.regionsOf(country);
  if (region == null || names.isEmpty) return layout;
  return PostalLayout(
    lines: layout.lines,
    cityInCapitals: layout.cityInCapitals,
    postalCodeInCapitals: layout.postalCodeInCapitals,
    region: RegionField(
      kind: region.kind,
      requiredInForm: region.requiredInForm,
      requiredOnInvoice: region.requiredOnInvoice,
      names: names,
      printsName: region.printsName,
    ),
  );
}

/// How the host writes a [PostalLayout]: the contract is data, the writing is
/// the application's.
extension PostalLines on PostalLayout {
  /// The lines of one address. [capitals] false writes the parts as given:
  /// an address inside a sentence or on one line is not a mailing address. A
  /// part left blank drops out, and so does a line with nothing left.
  List<String> render({
    required String postalCode,
    required String city,
    String region = '',
    bool capitals = true,
  }) {
    String part(PostalPart p) => switch (p) {
      PostalPart.postalCode => _cased(
        postalCode,
        capitals && postalCodeInCapitals,
      ),
      PostalPart.city => _cased(city, capitals && cityInCapitals),
      PostalPart.region => regionText(region),
    };
    return [
      for (final line in lines)
        line.map(part).where((p) => p.isNotEmpty).join(' '),
    ].where((l) => l.isNotEmpty).toList();
  }
}

/// Helpers for the region field of a layout: one place says how a region is
/// stored and whether an address of a country may hold it.
extension RegionOfLayout on PostalLayout {
  /// What the address prints for the region [code]: its name where the
  /// country's post prints names, else the code.
  String regionText(String code) {
    final c = regionCode(code);
    final field = region;
    if (field == null || !field.printsName) return c;
    return field.names[c] ?? c;
  }

  /// Why [code] cannot be the region of an address in this country, or null.
  RegionRefusal? regionRefusal(String code) {
    final c = regionCode(code);
    final field = region;
    if (c.isEmpty) {
      return field != null && field.requiredInForm
          ? RegionRefusal.missing
          : null;
    }
    if (!_regionShape.hasMatch(c)) return RegionRefusal.notACode;
    if (field == null) return null;
    if (field.names.isNotEmpty && !field.names.containsKey(c)) {
      return RegionRefusal.unknown;
    }
    return null;
  }
}

/// Why a region cannot be stored.
enum RegionRefusal { missing, notACode, unknown }

/// A region as it is stored: its code, trimmed and in upper case -- what both
/// editors of an address write.
String regionCode(String input) => input.trim().toUpperCase();

/// The shape the database holds (`subdivision_code`, 0785).
final RegExp _regionShape = RegExp(r'^[A-Z0-9-]{1,10}$');

String _cased(String value, bool upper) =>
    upper ? value.trim().toUpperCase() : value.trim();

/// #4105 -- the server's copy of each country's region facts, generated from
/// the installed layouts (`dart run tool/build_postal_region_rules_sql.dart`):
/// `{"IT": {"form": true, "invoice": "everyParty"}, ...}`, keyed by country,
/// sorted.
/// A country whose addresses have no region is absent.
@visibleForTesting
String postalRegionRulesJson() {
  final rules = <String, Map<String, Object>>{
    for (final c in installedPostalLayouts)
      if (c.layout.region case final region?)
        c.descriptor.capabilityId.split('.').last: {
          'form': region.requiredInForm,
          'invoice': region.requiredOnInvoice.name,
        },
  };
  final keys = rules.keys.toList()..sort();
  return jsonEncode({for (final k in keys) k: rules[k]});
}

/// #4105 -- `public.postal_region_rules()`, the SQL a migration carries.
String postalRegionRulesSql() {
  const quote = r'$fn$';
  return '''
create or replace function public.postal_region_rules()
returns jsonb language sql immutable set search_path = public as $quote
  select '${postalRegionRulesJson()}'::jsonb
$quote;
revoke execute on function public.postal_region_rules() from public, anon, authenticated;''';
}

/// #4105 -- the keys an issue is refused with for the region a country's own
/// invoices require, as `invoice_region_missing` (0792) answers them, for a
/// source that is not the server (the Demo): the seller's region where its
/// country asks for it, a customer's where it asks for every party's and the
/// customer is in the seller's country (one whose address names no country
/// is). A customer abroad is never refused for it.
List<String> invoiceRegionMissing({
  required String sellerCountry,
  required String sellerRegion,
  required String buyerCountry,
  required String buyerRegion,
}) {
  final seller = sellerCountry.trim().toUpperCase();
  final rule =
      postalLayoutOf(seller).region?.requiredOnInvoice ?? RegionOnInvoice.none;
  final buyer = buyerCountry.trim().isEmpty
      ? seller
      : buyerCountry.trim().toUpperCase();
  return [
    if (rule != RegionOnInvoice.none && sellerRegion.trim().isEmpty)
      'seller_region',
    if (rule == RegionOnInvoice.everyParty &&
        buyer == seller &&
        buyerRegion.trim().isEmpty)
      'buyer_region',
  ];
}

/// The street and the locality in the order of [country]; '' without a
/// street, since a town alone is not an address.
String addressLineOf({
  required String street,
  required String postalCode,
  required String city,
  required String country,
  String region = '',
}) {
  final line = street.trim();
  if (line.isEmpty) return '';
  final locality = postalLayoutOf(country)
      .render(postalCode: postalCode, city: city, region: region, capitals: false)
      .where((l) => l.trim().isNotEmpty)
      .join(', ');
  // a street taken over from the old free text already names its town
  final said = locality.isEmpty || foldForSearch(line).contains(foldForSearch(locality));
  return said ? line : '$line, $locality';
}
