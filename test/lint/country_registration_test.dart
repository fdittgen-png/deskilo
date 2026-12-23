// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A country's add-ons are registered once, in the composition lists, and the
// lists agree with what the packages declare and what the contract expects:
// every national package is a dependency of the app and every dependency has
// its package; every contribution a national package declares is named in
// exactly one composition file; no capability has two providers; every
// descriptor carries the current contract version of its capability, the
// capability prefix of its list and a module id that names its country; and
// every invoice profile sits inside the component of the capability whose
// recorded evidence it moves, so a change to it marks that evidence stale.
// The registration is checked here rather than written a second time.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/jurisdiction/installed_accounting_formats.dart';
import 'package:deskilo/core/jurisdiction/installed_archives.dart';
import 'package:deskilo/core/jurisdiction/installed_bank_statements.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_mentions.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/jurisdiction/installed_postal_layouts.dart';
import 'package:deskilo/core/jurisdiction/installed_registers.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_invoice_profiles.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/domain/country_coverage.dart'
    show CoverageOperation, coverageCapabilities;
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// A national add-on package directory: two lower-case letters after the
/// prefix. The contract (`_api`) and the shared standards are not national.
final _national = RegExp(r'^deskilo_jurisdiction_([a-z]{2})$');

/// A concrete contribution a package declares, by class name and kind.
final _declared = RegExp(
  r'^class (\w+) (?:extends|implements) (\w+Contribution)\b',
  multiLine: true,
);

/// One installed composition list: its kind, the capability prefix its
/// descriptors carry, the contract version they must match, whether the
/// capability is keyed by country (or by format), and its descriptors.
typedef _Composition = ({
  String kind,
  String prefix,
  String contract,
  bool byCountry,
  List<CapabilityDescriptor> descriptors,
});

/// Every composition list, by the descriptors its contributions carry.
List<_Composition> _compositions() => [
  (
    kind: 'vat filing',
    prefix: 'vat_filing.',
    contract: jurisdictionContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedVatFilings) c.descriptor],
  ),
  (
    kind: 'invoice profile',
    prefix: 'invoice_profile.',
    contract: invoiceProfileContractVersion,
    byCountry: false,
    descriptors: [for (final c in installedInvoiceProfiles) c.descriptor],
  ),
  (
    kind: 'invoice mentions',
    prefix: 'invoice_mentions.',
    contract: invoiceMentionsContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedInvoiceMentions) c.descriptor],
  ),
  (
    kind: 'archive',
    prefix: 'archive.',
    contract: archiveContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedArchives) c.descriptor],
  ),
  (
    kind: 'registers',
    prefix: 'registers.',
    contract: registersContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedRegisters) c.descriptor],
  ),
  (
    kind: 'accounting format',
    prefix: 'accounting_format.',
    contract: accountingFormatContractVersion,
    byCountry: false,
    descriptors: [for (final c in installedAccountingFormats) c.descriptor],
  ),
  (
    kind: 'payment slip',
    prefix: 'payment_slip.',
    contract: paymentSlipContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedPaymentSlips) c.descriptor],
  ),
  (
    kind: 'postal layout',
    prefix: 'postal_layout.',
    contract: postalLayoutContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedPostalLayouts) c.descriptor],
  ),
  (
    kind: 'bank statement',
    prefix: 'bank_statement.',
    contract: bankStatementContractVersion,
    byCountry: true,
    descriptors: [for (final c in installedBankStatements) c.descriptor],
  ),
];

/// The two-letter codes of the national package directories under
/// `packages/`, sorted.
List<String> _packageCountries() => [
  for (final name in directoryNames('packages'))
    if (_national.firstMatch(name) case final m?) m.group(1)!,
];

/// The composition files: every `installed_*.dart` under `lib/`, by path.
Map<String, String> _compositionSources() => {
  for (final f in handWrittenDartFiles('lib'))
    if (f.uri.pathSegments.last.startsWith('installed_'))
      f.path: f.readAsStringSync(),
};

/// Every contribution class declared by a national package, with the package
/// code and the file that declares it.
List<({String country, String name, String kind, String path})>
_declaredContributions() => [
  for (final cc in _packageCountries())
    for (final f in handWrittenDartFiles(
      'packages/deskilo_jurisdiction_$cc/lib',
    ))
      for (final m in _declared.allMatches(f.readAsStringSync()))
        (country: cc, name: m.group(1)!, kind: m.group(2)!, path: f.path),
];

void main() {
  test('every national package is a dependency of the app, and every national '
      'dependency has its package', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final declared = [
      for (final m in RegExp(
        r'^  deskilo_jurisdiction_([a-z]{2}):',
        multiLine: true,
      ).allMatches(pubspec))
        m.group(1)!,
    ]..sort();
    expect(declared, _packageCountries());
  });

  test('every contribution a national package declares is registered in '
      'exactly one composition file', () {
    final sources = _compositionSources();
    final contributions = _declaredContributions();
    // An empty scan would pass every expectation below: guard against it.
    expect(contributions.length, greaterThan(30));
    final problems = <String>[];
    for (final c in contributions) {
      final where = [
        for (final e in sources.entries)
          if (RegExp('\\b${c.name}\\(').hasMatch(e.value)) e.key,
      ];
      if (where.length != 1) {
        problems.add('${c.name} (${c.path}) is registered in $where');
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('no capability has two providers, and no module id is used twice', () {
    final modules = <String>{};
    for (final comp in _compositions()) {
      final ids = <String>{};
      for (final d in comp.descriptors) {
        expect(
          ids.add(d.capabilityId),
          isTrue,
          reason: '${comp.kind}: two providers of ${d.capabilityId}',
        );
        expect(
          modules.add(d.moduleId),
          isTrue,
          reason: 'the module id ${d.moduleId} is used twice',
        );
      }
    }
  });

  test('every installed descriptor is written against the current contract of '
      'its capability and names its capability and its country', () {
    final countries = _packageCountries().toSet();
    for (final comp in _compositions()) {
      expect(comp.descriptors, isNotEmpty, reason: comp.kind);
      for (final d in comp.descriptors) {
        final why = '${comp.kind}: ${d.moduleId}';
        expect(d.contractVersion, comp.contract, reason: why);
        expect(d.capabilityId, startsWith(comp.prefix), reason: why);
        expect(d.implementationVersion, isNotEmpty, reason: why);
        expect(d.formatVersion, isNotEmpty, reason: why);
        // The module id's first segment is the package's country code; the
        // removal check and the coverage table both rely on it.
        final owner = d.moduleId.split('.').first;
        expect(countries, contains(owner), reason: why);
        if (comp.byCountry) {
          expect(d.country, owner.toUpperCase(), reason: why);
        }
      }
    }
  });

  test('every invoice profile is inside the component of the capability whose '
      'evidence it moves', () {
    final manifest = jsonDecode(
      File('docs/product/capabilities.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final id = coverageCapabilities[CoverageOperation.einvoiceGeneration]!;
    final capability = (manifest['capabilities']! as List)
        .cast<Map<String, Object?>>()
        .singleWhere((c) => c['id'] == id);
    final component = (capability['component']! as List).cast<String>();
    final profiles = [
      for (final c in _declaredContributions())
        if (c.kind == 'InvoiceProfileContribution') c,
    ];
    expect(profiles, hasLength(installedInvoiceProfiles.length));
    for (final p in profiles) {
      // A component entry is a file or a directory ending in a slash.
      final covered = component.any(
        (path) =>
            path == p.path || (path.endsWith('/') && p.path.startsWith(path)),
      );
      expect(covered, isTrue, reason: '${p.name} (${p.path}) is outside $id');
    }
  });
}
