// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../country/postal_geography.dart';
import '../trace/traced_compute.dart';
import '../vat/tax_reference_active.dart';

part 'tax_reference_bundle_asset.g.dart';

/// Where the app ships its copy of the tax reference data (#2477): built
/// from the same seed as the migration by `tool/build_tax_reference_seed.dart`.
const _taxReferenceAssetPath = 'assets/instance/tax_reference.json';

/// The set parsed from [json] -- marked as the bundle's, never the server's.
TaxReferenceSet _parseTaxReferenceBundle(String json) => TaxReferenceSet.parse(
      jsonDecode(json),
      origin: TaxReferenceOrigin.bundle,
    );

/// How the app reads the bundled copy -- the asset, or a canned set in tests.
/// It is what a self-hosted or F-Droid build stands on when the installation
/// cannot answer: no default server is assumed.
@Riverpod(keepAlive: true)
Future<TaxReferenceSet> Function() taxReferenceBundleLoader(Ref ref) =>
    () async => _parseTaxReferenceBundle(await rootBundle.loadString(_taxReferenceAssetPath));

/// Installs the bundled copy as the snapshot the VAT functions run on (#2478).
/// Called once at start-up, before anything renders: the app then answers
/// "is this country in the EU" with no server, and the installation's own
/// rows replace it when they arrive.
///
/// #3102 (PERF-8) — about 194 KB of JSON: decoded off the UI isolate
/// (`compute`; on the web it stays on the one thread there is), while the
/// rest of start-up runs.
///
/// #4536 -- the countries and subdivisions an address may name are rows of the same copy: installed here, so no compiled
/// copy of them is part of the first load.
Future<void> installBundledTaxReference() async {
  final set = await tracedCompute(
    _parseTaxReferenceBundle,
    await rootBundle.loadString(_taxReferenceAssetPath),
    area: 'instance',
    what: 'the tax reference parsing',
  );
  ActiveTaxReference.install(set);
  PostalGeography.install(countries: postalCountriesOfReference(set), regions: subdivisionsOfReference(set));
}
