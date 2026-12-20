// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- what a country's operations can do in this installation, read from what already exists: the operating
// catalogue, the installed national modules and connectors, the dated rules of the tax reference, the capability
// evidence and the server's counter registry. Nothing here is a new registry or a compliance flag: a cell is DERIVED,
// and "qualified" comes only from a per-country record that says so (a counter registry row a professional confirmed,
// or a passing production record of `docs/product/capabilities.json` that names the country and the operation).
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

/// The operations a country's coverage is read for: VAT filing, e-invoice generation apart from its transmission, the
/// counter with and without a fiscal register obligation, then banking, the national document format, the accounting
/// export, the yearly archive, the public holiday source and the country's own payment means. The generated table, the
/// scenario set and a country-scoped evidence record (`operation` in `docs/product/capabilities.json`) name them by
/// [Enum.name].
enum CoverageOperation {
  vatFiling,
  einvoiceGeneration,
  einvoiceTransmission,
  counterSale,
  fiscalCounterSale,
  banking,
  documentFormat,
  accountingExport,
  archive,
  holidays,
  payments;

  /// Whether a national module carries this operation, so that a catalogue country without any module reads
  /// "catalogue only". Banking, holidays and payments are read from the catalogue's own data or from a source that
  /// serves every country, so they are derived for every catalogue country.
  bool get national => !const {banking, holidays, payments}.contains(this);

  /// Whether a country-scoped evidence record may name this operation. The counter is qualified by its own
  /// registry row (`counter_country_operations.confirmed`), so a second record could only contradict it.
  bool get recordable => !_counterRegimes.containsKey(this);
}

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
  CoverageOperation.banking: 'bank.reconciliation',
  CoverageOperation.accountingExport: 'accounting.export',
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

/// A dated evidence record of `docs/product/capabilities.json` that names one country and one operation, as the
/// coverage reads it: what it reaches ([EvidenceStanding.production] only for a passing production record whose
/// component has not moved), and the release and release channel it was taken on, which a cell it decides names.
typedef CountryRecord = ({EvidenceStanding standing, String release, String channel});

/// The installed modules of one country, as the installed lists and the connectors name them, and the catalogue data
/// the operations a national module does not carry read (the banking scheme, the wallets). Filled by
/// `installedModulesOf` for this build and by tests for a made-up one; [countryCoverage] reads it.
class CountryModules {
  const CountryModules({
    this.installed = false,
    this.vatWriter,
    this.vatFormatVersion = '',
    this.channel,
    this.channelFormat,
    this.crossBorderChannel,
    this.bankingScheme,
    this.bankStatementRules = false,
    this.invoiceMentions,
    this.postalLayout = false,
    this.accountingFormat,
    this.archive,
    this.readableHandover = false,
    this.paymentMeans = const [],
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

  /// The catalogue's banking scheme of the country (`sepa`, `ch`), the shape of its account form; null outside it.
  final String? bankingScheme;

  /// An installed contribution reads this country's bank statements (national account parts, label prefixes).
  final bool bankStatementRules;

  /// The installed national invoice mentions, as module id and format version (`fr.invoice_mentions v1`).
  final String? invoiceMentions;

  /// An installed postal layout writes this country's addresses.
  final bool postalLayout;

  /// The installed accounting export whose chart is this country's, as module id and format version.
  final String? accountingFormat;

  /// The installed archive contribution, as module id and format version.
  final String? archive;

  /// The installed archive declares the readable handover, which its contract keeps for a country that prescribes no
  /// national audit file: the national export obligation does not apply.
  final bool readableHandover;

  /// The country's own payment means: an installed payment slip (module id and format version) and the phone wallets
  /// the catalogue names for it.
  final List<String> paymentMeans;
}

/// What is known beyond the build: the standing of each operation's capability, the country's own evidence records,
/// the counter registry's rows by regime, whether the server generates the country's public holidays and what the
/// open-data holiday source was measured to list, and whether this
/// installation configured the national connector (null where the reader does not know: the public table). The table
/// tool fills it from the repository; the application passes what it has read.
class CoverageEvidence {
  const CoverageEvidence({
    this.standings = const {},
    this.records = const {},
    this.counter = const {},
    this.serverHolidays = false,
    this.holidaySource,
    this.channelConfigured,
  });

  final Map<CoverageOperation, EvidenceStanding> standings;

  /// The best record per operation that names this country; it outranks the capability-wide [standings].
  final Map<CoverageOperation, CountryRecord> records;
  final Map<String, List<CounterRegistryRow>> counter;

  /// The server's `public_holidays(country, year)` has rules for this country.
  final bool serverHolidays;

  /// The open-data holiday source's measured coverage of the country (`regional`, `national only`); null where it
  /// was not measured. Held here rather than with the modules because the measurement belongs to the workspace
  /// feature, which the money feature does not import.
  final String? holidaySource;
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
/// A country outside the catalogue is unknown everywhere; a catalogue country with no national module is catalogue
/// only in the operations a national module carries ([CoverageOperation.national]) and read from its own source in
/// the others.
CountryCoverage countryCoverage({
  required String country,
  required bool inCatalogue,
  required CountryModules modules,
  required TaxReferenceSet reference,
  CoverageEvidence evidence = const CoverageEvidence(),
}) {
  final c = country.trim().toUpperCase();
  final confirmation = _confirmation(reference, c);
  if (!inCatalogue) {
    return CountryCoverage(
      country: c,
      reference: confirmation,
      cells: {for (final op in CoverageOperation.values) op: const CoverageCell(CoverageStatus.unknown)},
    );
  }
  CoverageCell proven(CoverageOperation op, String detail) => _proven(evidence, op, detail);
  final cells = <CoverageOperation, CoverageCell>{
    CoverageOperation.vatFiling: _vatFiling(c, modules, reference, proven),
    CoverageOperation.einvoiceGeneration: proven(CoverageOperation.einvoiceGeneration, modules.channelFormat ?? 'en16931Ubl'),
    CoverageOperation.einvoiceTransmission: _transmission(c, modules, reference, evidence.channelConfigured, proven),
    for (final MapEntry(key: op, value: regime) in _counterRegimes.entries) op: _counter(evidence.counter[regime] ?? const []),
    ..._furtherOperations(modules, evidence, proven),
  };
  return CountryCoverage(
    country: c,
    reference: confirmation,
    cells: {
      for (final op in CoverageOperation.values)
        op: op.national && !modules.installed ? const CoverageCell(CoverageStatus.catalogueOnly) : cells[op]!,
    },
  );
}

/// The cell of an implementation that exists: a record naming this country decides first (a passing production
/// record qualifies, a moved one is stale); otherwise the capability-wide standing can only mark it stale, because a
/// record that names no country proves nothing about this one. A sandbox record stays test only.
CoverageCell _proven(CoverageEvidence evidence, CoverageOperation op, String detail) {
  final record = evidence.records[op];
  String dated(CountryRecord r) => [detail, '${r.release} on ${r.channel}'].where((s) => s.isNotEmpty).join(', ');
  return switch (record) {
    (standing: EvidenceStanding.production, release: _, channel: _) && final r =>
      CoverageCell(CoverageStatus.qualified, dated(r)),
    (standing: EvidenceStanding.stale, release: _, channel: _) && final r => CoverageCell(CoverageStatus.stale, dated(r)),
    _ => CoverageCell(
      evidence.standings[op] == EvidenceStanding.stale ? CoverageStatus.stale : CoverageStatus.testOnly,
      detail,
    ),
  };
}

/// Banking, the document format, the accounting export, the archive, the holiday source and the payment means, each
/// read from the installed list or catalogue field that already carries it. Where nothing states whether the country
/// has a rule, the cell is unknown, never "not applicable".
Map<CoverageOperation, CoverageCell> _furtherOperations(
  CountryModules modules,
  CoverageEvidence evidence,
  CoverageCell Function(CoverageOperation, String) proven,
) {
  const unknown = CoverageCell(CoverageStatus.unknown);
  return {
    CoverageOperation.banking: switch (modules.bankingScheme) {
      null => unknown,
      final scheme => proven(CoverageOperation.banking, modules.bankStatementRules ? '$scheme, statement rules' : scheme),
    },
    CoverageOperation.documentFormat: switch (modules.invoiceMentions) {
      final mentions? => proven(CoverageOperation.documentFormat, mentions),
      // An address layout alone says nothing about what an invoice of the country must state.
      null => modules.postalLayout ? const CoverageCell(CoverageStatus.unknown, 'postal layout only') : unknown,
    },
    CoverageOperation.accountingExport: switch (modules.accountingFormat) {
      final format? => proven(CoverageOperation.accountingExport, format),
      null when modules.readableHandover => const CoverageCell(CoverageStatus.notApplicable, 'readable-handover'),
      null => unknown,
    },
    CoverageOperation.archive: switch (modules.archive) {
      final archive? => proven(CoverageOperation.archive, archive),
      null => unknown,
    },
    CoverageOperation.holidays: switch ((evidence.serverHolidays, evidence.holidaySource)) {
      (true, final source) =>
        proven(CoverageOperation.holidays, source == null ? 'public_holidays' : 'public_holidays, Nager.Date, $source'),
      (false, final source?) => proven(CoverageOperation.holidays, 'Nager.Date, $source'),
      (false, null) => unknown,
    },
    CoverageOperation.payments: modules.paymentMeans.isEmpty
        ? unknown
        : proven(CoverageOperation.payments, modules.paymentMeans.join(', ')),
  };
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
