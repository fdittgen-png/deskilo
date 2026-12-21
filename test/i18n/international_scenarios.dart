// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5122 -- the international scenario set (test/fixtures/i18n_scenarios.json) and the app's answer to each of its
// operations, shared by test/i18n/international_scenarios_test.dart. Every answer comes from the code a screen or a
// document calls (the place-of-supply rule, the issuing gate, the dated reference, the document and reader language,
// the money and clock formats, the country coverage); nothing here decides on its own.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/seed/demo_london_seed.dart';
import 'package:deskilo/core/demo/seed/demo_new_york_seed.dart';
import 'package:deskilo/core/demo/seed/demo_people_seed.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_seed.dart';
import 'package:deskilo/core/demo/seed/demo_trade_city_seed.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/locale/report_language.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../tool/country_operations/sources.dart';

const scenarioFixturePath = 'test/fixtures/i18n_scenarios.json';

/// The fixture, as committed.
Map<String, Object?> loadScenarioFixture() =>
    (jsonDecode(File(scenarioFixturePath).readAsStringSync()) as Map).cast<String, Object?>();

/// The scenarios of [fixture].
List<Map<String, Object?>> scenariosOf(Map<String, Object?> fixture) =>
    (fixture['scenarios']! as List).cast<Map<String, Object?>>();

/// The digest a fixture of [version] with [scenarios] must carry: a changed scenario changes it, so the version and
/// the digest move together or the test says which to bump.
String scenarioDigest(int version, List<Map<String, Object?>> scenarios) =>
    cacheDigest('i18n-scenarios-v$version', [for (final s in scenarios) jsonEncode(s)], 16);

/// The dimensions every scenario states, and the operations every scenario expects.
const scenarioDimensions = [
  'id',
  'case',
  'house',
  'issuer',
  'buyer',
  'supply',
  'region',
  'language',
  'document_language',
  'format_locale',
  'clock',
  'reference_date',
  'modules',
  'historical_document',
  'amount_minor',
  'expected',
];

const scenarioOperations = [
  'vat_category',
  'issues',
  'standard_rates',
  'required_document_language',
  'document_locale',
  'report_language',
  'money_symbol',
  'money_named',
  'wall_time',
  'modules',
  'coverage',
  'rendered_locale',
];

/// The operations that decide (tax, issuing, rules, documents, coverage): a change of how a reader READS -- the
/// format locale, the reader's language, the device clock -- never moves one of them.
const decidingOperations = [
  'vat_category',
  'issues',
  'standard_rates',
  'required_document_language',
  'document_locale',
  'modules',
  'coverage',
  'rendered_locale',
];

/// What a Demo house states about itself, read from its seed: a scenario that names one must agree with it.
typedef HouseFacts = ({String country, String currency, String timeZone, String? vatRegime});

HouseFacts _fromWorkspace(Workspace w) =>
    (country: w.countryCode, currency: w.currencyCode, timeZone: w.timezone, vatRegime: w.vatRegime);

HouseFacts _fromCity(DemoTradeCity c) =>
    (country: c.countryCode, currency: c.currency, timeZone: c.timezone, vatRegime: null);

final Map<String, HouseFacts Function()> demoHouses = {
  'demo:paris': () {
    final repo = FakeWorkspaceRepository.withWorkspace();
    seedDemoIdentity(repo);
    return _fromWorkspace(repo.workspaces.firstWhere((w) => w.id == 'ws-1'));
  },
  'demo:leipzig': () => _fromWorkspace(demoSecondSpace()),
  'demo:zurich': () => _fromCity(demoZurich),
  'demo:milan': () => _fromCity(demoMilan),
  'demo:london': () => _fromWorkspace(demoLondonSpace()),
  'demo:new_york': () => _fromWorkspace(demoNewYorkSpace()),
};

/// The inputs a scenario is evaluated with: the bundled reference, and the evidence, country records, counter registry
/// and server holiday rules the country coverage table reads (docs/domain/COUNTRY_COVERAGE.md), so a scenario and the
/// table never disagree on a cell.
class ScenarioWorld {
  ScenarioWorld._(this.bundle, this.standings, this.records, this.counter, this.holidays);

  factory ScenarioWorld.load([String root = '.']) {
    tzdata.initializeTimeZones();
    return ScenarioWorld._(
      TaxReferenceSet.parse(
        jsonDecode(File('$root/assets/instance/tax_reference.json').readAsStringSync()),
        origin: TaxReferenceOrigin.bundle,
      ),
      evidenceStandings(root),
      countryRecords(root),
      counterRegistry(root),
      serverHolidayCountries(root),
    );
  }

  final TaxReferenceSet bundle;
  final Map<CoverageOperation, EvidenceStanding> standings;
  final Map<String, Map<CoverageOperation, CountryRecord>> records;
  final Map<String, Map<String, List<CounterRegistryRow>>> counter;
  final Set<String> holidays;
}

Map<String, Object?> _map(Object? o) => (o! as Map).cast<String, Object?>();

/// The app's answer to every operation of [s]. A dimension the scenario leaves out is a defect of the fixture and
/// throws, rather than being read as a default.
Map<String, Object?> evaluateScenario(ScenarioWorld world, Map<String, Object?> s) {
  final issuer = _map(s['issuer']);
  final buyer = _map(s['buyer']);
  final country = issuer['country']! as String;
  final currency = issuer['currency']! as String;
  final day = s['reference_date']! as String;
  final reference = world.bundle.on(day);
  final region = s['region']! as String;
  final formatLocale = s['format_locale']! as String;
  final languages = reference.documentLanguagesOf(country);

  final document = businessDocumentLocaleOf(
    country: country,
    locale: s['document_language']! as String,
    reference: reference,
  );
  final coverage = installedCountryCoverage(
    country,
    reference,
    evidence: CoverageEvidence(
      standings: world.standings,
      records: world.records[country] ?? const {},
      counter: world.counter[country] ?? const {},
      serverHolidays: world.holidays.contains(country),
      holidaySource: holidaySourceOf(country),
    ),
  );
  final modules = installedModulesOf(country);
  final instant = DateTime.parse(_map(s['clock'])['instant']! as String);
  final wall = tz.TZDateTime.from(instant, tz.getLocation(issuer['time_zone']! as String));
  final format = AppFormat(locale: formatLocale, currencyCode: currency);
  final minor = s['amount_minor']! as int;
  final money = format.money(minor);

  return {
    'vat_category': supplyVatCategory(
      treatment: VatTreatment.auto,
      supply: SupplyClass.fromWire(s['supply']! as String),
      sellerVatRegistered: issuer['vat_registered']! as bool,
      sellerCountry: country,
      buyerCountry: buyer['country']! as String,
      buyerCapacity: buyer['capacity']! as String,
      reference: reference,
    ),
    'issues': reference.issuesFor(country),
    'standard_rates': [
      for (final r in reference.where(TaxDomain.rate, country: country))
        if (r.country == country && (r.value as RateValue).group == 'standard') (r.value as RateValue).percent,
    ]..sort(),
    'required_document_language': languages?.requiredBySubdivision[region],
    'document_locale': '${document.language}/${document.formatLocale}',
    'report_language': resolveReportLanguage(
      memberLocale: s['language']! as String,
      workspaceLocale: s['document_language']! as String,
      countryLanguages: languages?.languages ?? const [],
    ),
    'money_symbol': money.replaceAll(RegExp(r'[\d\s.,\u00a0\u202f\u2019\x27\-\u2212]'), ''),
    'money_named': format.moneyNamed(currency).formatMinor(minor).replaceAll(RegExp(r'[^A-Z]'), ''),
    'wall_time': '${isoDay(wall)}T${hhmm(wall)}',
    'modules': {'vat_writer': modules.vatWriter, 'channel': modules.channel},
    'coverage': {
      for (final op in CoverageOperation.values) op.name: coverage[op].status.name,
    },
    'rendered_locale': _rendered(s, country, reference),
  };
}

/// How a document of the scenario's history renders now: null on a clean installation (no history), else the
/// frozen language of an invoice issued after 0753 or the business's for one issued before it.
String? _rendered(Map<String, Object?> s, String country, TaxReferenceSet reference) {
  final history = s['historical_document'];
  if (history == null) return null;
  final h = _map(history);
  final invoice = Invoice(
    id: 'scenario-${s['id']}',
    workspaceId: 'ws',
    memberId: 'm',
    number: 'H-1',
    issuedAt: DateTime.parse(h['issued_at']! as String),
    title: 'history',
    lines: const [],
    totalCents: s['amount_minor']! as int,
    currency: _map(s['issuer'])['currency']! as String,
    memberName: 'Synthetic buyer',
    memberAddress: '',
    workspaceName: 'Synthetic house',
    workspaceAddress: '',
    issuerName: 'Synthetic issuer',
    signature: 's',
  ).copyWith(documentLanguage: h['language'] as String?, formatLocale: h['format_locale'] as String?);
  final r = invoiceDocumentLocaleOf(
    invoice,
    country: country,
    locale: s['document_language']! as String,
    reference: reference,
  );
  return '${r.language}/${r.formatLocale}';
}

/// The operations of [s] whose answer differs from what it expects, each with both values.
List<String> scenarioMismatches(Map<String, Object?> s, Map<String, Object?> actual) {
  final expected = _map(s['expected']);
  return [
    for (final op in scenarioOperations)
      if (jsonEncode(op == 'modules' ? s['modules'] : expected[op]) != jsonEncode(actual[op]))
        '${s['id']} · $op: expected ${jsonEncode(op == 'modules' ? s['modules'] : expected[op])}, the app answers ${jsonEncode(actual[op])}',
  ];
}

/// What a passing scenario qualifies, apart from its pass: a release check is never a legal certification.
/// `unsupported` -- the app does not issue for the issuer, or knows no VAT filing for it (unknown, unavailable,
/// catalogue only); `stale` -- a recorded proof moved on since; `external qualification outstanding` -- tested here,
/// no authority or platform acceptance recorded; `qualified` -- a per-country record confirms every operation. The
/// other operations of the country stand in docs/domain/COUNTRY_COVERAGE.md.
String qualificationOf(Map<String, Object?> s) {
  final expected = _map(s['expected']);
  final cells = _map(expected['coverage']);
  if (expected['issues'] != true || const {'unknown', 'unavailable', 'catalogueOnly'}.contains(cells['vatFiling'])) {
    return 'unsupported';
  }
  final words = cells.values.toSet();
  if (words.contains('stale')) return 'stale';
  if (words.contains('testOnly') || words.contains('needsSetup')) return 'external qualification outstanding';
  return 'qualified';
}
