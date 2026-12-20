// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- what a country's operations can do in this installation, read from what already exists: the operating
// catalogue, the installed national modules and connectors, the dated rules of the tax reference, the capability
// evidence and the server's counter registry. Nothing here is a new registry or a compliance flag: a cell is DERIVED,
// and "qualified" comes only from a per-country record that says so (a counter registry row a professional confirmed).
// The generated table (`dart run tool/build_country_coverage.dart`) and the screens call the same [countryCoverage].
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'counter_till.dart' show CounterOperation;

/// The status of one operation in one country. Distinct words, never collapsed into "supported".
enum CoverageStatus {
  /// The rule does not apply in this country (it taxes sales, not value added).
  notApplicable,

  /// Nothing here says whether the obligation exists: never read as optional.
  unknown,

  /// The obligation is known and nothing installed carries it.
  unavailable,

  /// It is installed and this installation has not configured it.
  needsSetup,

  /// It is installed and tested in the repository; no acceptance is recorded.
  testOnly,

  /// A per-country record confirms it.
  qualified,

  /// A recorded proof exists but its component moved on since.
  stale,

  /// The country is in the operating catalogue and no module of it is installed.
  catalogueOnly,
}

/// The operations of the first slice (#5116): VAT filing, e-invoice generation apart from its transmission, and the
/// counter, with and without a fiscal register obligation.
enum CoverageOperation { vatFiling, einvoiceGeneration, einvoiceTransmission, counterSale, fiscalCounterSale }

/// The registry regime of each counter operation (`counter_country_operations.regime`).
const Map<CoverageOperation, String> _counterRegimes = {
  CoverageOperation.counterSale: 'none',
  CoverageOperation.fiscalCounterSale: 'register_required',
};

/// The capability of `docs/product/capabilities.json` whose evidence an operation reads; VAT filing has none, its
/// writers' tests are its evidence.
const Map<CoverageOperation, String> coverageCapabilities = {
  CoverageOperation.einvoiceGeneration: 'einvoice.generate',
  CoverageOperation.einvoiceTransmission: 'einvoice.transmit',
};

/// What the evidence of an implementation reaches.
enum EvidenceStanding {
  /// Tests the repository runs on every change (or a sandbox record): it works here, nothing more.
  gated,

  /// A recorded proof whose component has changed since.
  stale,

  /// A production record for this very country.
  production,
}

/// Whether the country's own reference rows are confirmed against their source (`tax_reference.confirmed`).
enum ReferenceConfirmation { noRows, none, partly, all }

/// One counter operation of the server registry for one country and regime.
typedef CounterRegistryRow = ({String operation, bool supported, bool confirmed});

/// The installed modules of one country, as the installed lists and the connectors name them.
class CountryModules {
  const CountryModules({
    this.installed = false,
    this.vatWriter,
    this.vatFormatVersion = '',
    this.channel,
    this.channelFormat,
    this.crossBorderChannel,
  });

  /// Some installed list carries a contribution of this country.
  final bool installed;

  /// The module id of the installed VAT filing writer (`fr.vat_filing`), and the format version it writes.
  final String? vatWriter;
  final String vatFormatVersion;

  /// The national e-invoice connector (`it_sdi`) and the format it sends; null where the country has none.
  final String? channel;
  final String? channelFormat;

  /// The connector that crosses borders (`peppol`): where the country asks for no national platform, it carries a
  /// mandate the reference states.
  final String? crossBorderChannel;
}

/// What is known beyond the build: the standing of each operation's capability, the counter registry's rows by regime,
/// and whether this installation configured the national connector (null where the reader does not know: the public
/// table).
class CoverageEvidence {
  const CoverageEvidence({this.standings = const {}, this.counter = const {}, this.channelConfigured});

  final Map<CoverageOperation, EvidenceStanding> standings;
  final Map<String, List<CounterRegistryRow>> counter;
  final bool? channelConfigured;
}

/// One cell: the status and the fact it rests on (a module and version, a format, a mandate's first day).
class CoverageCell {
  const CoverageCell(this.status, [this.detail = '']);

  final CoverageStatus status;
  final String detail;

  @override
  bool operator ==(Object other) => other is CoverageCell && other.status == status && other.detail == detail;

  @override
  int get hashCode => Object.hash(status, detail);

  @override
  String toString() => detail.isEmpty ? status.name : '${status.name} ($detail)';
}

/// One country's coverage.
class CountryCoverage {
  const CountryCoverage({required this.country, required this.reference, required this.cells});

  final String country;
  final ReferenceConfirmation reference;
  final Map<CoverageOperation, CoverageCell> cells;

  CoverageCell operator [](CoverageOperation op) => cells[op]!;
}

/// The coverage of [country]. [reference] is the tax reference resolved to the day asked (one version per value).
CountryCoverage countryCoverage({
  required String country,
  required bool inCatalogue,
  required CountryModules modules,
  required TaxReferenceSet reference,
  CoverageEvidence evidence = const CoverageEvidence(),
}) {
  final c = country.trim().toUpperCase();
  final confirmation = _confirmation(reference, c);
  CountryCoverage all(CoverageCell cell) => CountryCoverage(
    country: c,
    reference: confirmation,
    cells: {for (final op in CoverageOperation.values) op: cell},
  );
  if (!inCatalogue) return all(const CoverageCell(CoverageStatus.unknown));
  if (!modules.installed) return all(const CoverageCell(CoverageStatus.catalogueOnly));
  CoverageCell proven(CoverageOperation op, String detail) => CoverageCell(switch (evidence.standings[op]) {
    EvidenceStanding.production => CoverageStatus.qualified,
    EvidenceStanding.stale => CoverageStatus.stale,
    EvidenceStanding.gated || null => CoverageStatus.testOnly,
  }, detail);
  return CountryCoverage(
    country: c,
    reference: confirmation,
    cells: {
      CoverageOperation.vatFiling: _vatFiling(c, modules, reference, proven),
      CoverageOperation.einvoiceGeneration: proven(
        CoverageOperation.einvoiceGeneration,
        modules.channelFormat ?? 'en16931Ubl',
      ),
      CoverageOperation.einvoiceTransmission: _transmission(c, modules, reference, evidence.channelConfigured, proven),
      for (final MapEntry(key: op, value: regime) in _counterRegimes.entries) op: _counter(evidence.counter[regime] ?? const []),
    },
  );
}

CoverageCell _vatFiling(
  String c,
  CountryModules modules,
  TaxReferenceSet reference,
  CoverageCell Function(CoverageOperation, String) proven,
) {
  final gate = reference.lookup(TaxDomain.issuingGate, c, 'gate')?.value;
  if (gate is IssuingGateValue && gate.taxSystem != 'vat') {
    return CoverageCell(CoverageStatus.notApplicable, gate.taxSystem);
  }
  if (modules.vatWriter case final writer?) {
    return proven(CoverageOperation.vatFiling, '$writer ${modules.vatFormatVersion}'.trim());
  }
  final hasRates = reference.where(TaxDomain.rate, country: c).any((r) => r.country == c);
  return CoverageCell(hasRates ? CoverageStatus.unavailable : CoverageStatus.unknown);
}

CoverageCell _transmission(
  String c,
  CountryModules modules,
  TaxReferenceSet reference,
  bool? configured,
  CoverageCell Function(CoverageOperation, String) proven,
) {
  CoverageCell connector(String channel, [String detail = '']) => configured == false
      ? CoverageCell(CoverageStatus.needsSetup, channel)
      : proven(CoverageOperation.einvoiceTransmission, '$channel$detail');
  if (modules.channel case final channel?) return connector(channel);
  final gate = reference.lookup(TaxDomain.issuingGate, c, 'gate')?.value;
  if (gate is IssuingGateValue && gate.nationalChannelRequired) {
    return const CoverageCell(CoverageStatus.unavailable, 'national platform');
  }
  final starts = [
    for (final r in reference.where(TaxDomain.mandate, country: c))
      if (r.country == c && r.value is MandateValue) (r.value as MandateValue).from,
  ]..sort();
  // A mandate the reference states and no connector carries; none stated is not "none applies".
  if (starts.isEmpty) return const CoverageCell(CoverageStatus.unknown);
  return switch (modules.crossBorderChannel) {
    final channel? => connector(channel, ', mandate from ${starts.first}'),
    null => CoverageCell(CoverageStatus.unavailable, 'mandate from ${starts.first}'),
  };
}

CoverageCell _counter(List<CounterRegistryRow> rows) {
  final selling = [for (final r in rows) if (CounterOperation.selling.contains(CounterOperation.fromWire(r.operation))) r];
  if (selling.isEmpty) return const CoverageCell(CoverageStatus.unknown);
  if (selling.any((r) => !r.supported)) return const CoverageCell(CoverageStatus.unavailable);
  return CoverageCell(selling.every((r) => r.confirmed) ? CoverageStatus.qualified : CoverageStatus.testOnly);
}

ReferenceConfirmation _confirmation(TaxReferenceSet reference, String c) {
  final own = [for (final r in reference.rows) if (r.country == c) r];
  if (own.isEmpty) return ReferenceConfirmation.noRows;
  final confirmed = own.where((r) => r.confirmed).length;
  return confirmed == 0
      ? ReferenceConfirmation.none
      : confirmed == own.length
      ? ReferenceConfirmation.all
      : ReferenceConfirmation.partly;
}
