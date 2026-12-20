// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the country coverage read model: each status comes from a named source (catalogue, installed module,
// dated rule, evidence, counter registry), "qualified" only from a per-country record, and an obligation nobody
// states stays unknown rather than optional.
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

TaxReferenceRow _row(String country, TaxValue value, {String key = 'k', bool confirmed = false}) => TaxReferenceRow(
  country: country,
  key: key,
  validFrom: '1900-01-01',
  value: value,
  source: 'test',
  confirmed: confirmed,
);

const _rate = RateValue(label: 'standard', percent: 20, group: 'standard', category: 'S');

CountryCoverage _of(
  String country, {
  bool inCatalogue = true,
  CountryModules modules = const CountryModules(installed: true),
  List<TaxReferenceRow> rows = const [],
  Map<CoverageOperation, EvidenceStanding> evidence = const {},
  Map<CoverageOperation, CountryRecord> records = const {},
  Map<String, List<CounterRegistryRow>> counter = const {},
  bool serverHolidays = false,
  String? holidaySource,
  bool? configured,
}) => countryCoverage(
  country: country,
  inCatalogue: inCatalogue,
  modules: modules,
  reference: TaxReferenceSet(rows),
  evidence: CoverageEvidence(
    standings: evidence,
    records: records,
    counter: counter,
    serverHolidays: serverHolidays,
    holidaySource: holidaySource,
    channelConfigured: configured,
  ),
);

CountryRecord _record(EvidenceStanding standing) => (standing: standing, release: '2026.12.1', channel: 'production');

void main() {
  test('a catalogue country with no installed module is catalogue only in every operation a national module carries',
      () {
    final c = _of('BE', modules: const CountryModules(), rows: [_row('BE', _rate)]);
    expect({for (final op in CoverageOperation.values) if (op.national) c[op].status}, {CoverageStatus.catalogueOnly});
    expect({for (final op in CoverageOperation.values) if (!op.national) c[op].status}, {CoverageStatus.unknown});
  });

  test('banking, holidays and payments read their own source even where no national module is installed', () {
    final c = _of('BE',
        modules: const CountryModules(bankingScheme: 'sepa', paymentMeans: ['wero']), holidaySource: 'national only');
    expect(c[CoverageOperation.banking], const CoverageCell(CoverageStatus.testOnly, 'sepa'));
    expect(c[CoverageOperation.holidays], const CoverageCell(CoverageStatus.testOnly, 'Nager.Date, national only'));
    expect(c[CoverageOperation.payments], const CoverageCell(CoverageStatus.testOnly, 'wero'));
    expect(c[CoverageOperation.archive].status, CoverageStatus.catalogueOnly);
  });

  test('a country outside the catalogue is unknown, never catalogue only', () {
    final c = _of('NZ', inCatalogue: false);
    expect(c.cells.values.map((v) => v.status).toSet(), {CoverageStatus.unknown});
    expect(c.reference, ReferenceConfirmation.noRows);
  });

  group('VAT filing', () {
    test('an installed writer is test only, with its module and format version', () {
      final c = _of('FR', modules: const CountryModules(installed: true, vatWriter: 'fr.vat_filing', vatFormatVersion: 'v2'));
      expect(c[CoverageOperation.vatFiling], const CoverageCell(CoverageStatus.testOnly, 'fr.vat_filing v2'));
    });

    test('stale and per-country production evidence change the word, nothing else does', () {
      const writer = CountryModules(installed: true, vatWriter: 'fr.vat_filing');
      expect(_of('FR', modules: writer, evidence: {CoverageOperation.vatFiling: EvidenceStanding.stale})[CoverageOperation.vatFiling].status,
          CoverageStatus.stale);
      expect(
          _of('FR', modules: writer, records: {CoverageOperation.vatFiling: _record(EvidenceStanding.production)})[
              CoverageOperation.vatFiling],
          const CoverageCell(CoverageStatus.qualified, 'fr.vat_filing, 2026.12.1 on production'));
    });

    test('known rates and no writer are unavailable; no rule at all is unknown', () {
      expect(_of('IE', rows: [_row('IE', _rate)])[CoverageOperation.vatFiling].status, CoverageStatus.unavailable);
      expect(_of('IE')[CoverageOperation.vatFiling].status, CoverageStatus.unknown);
    });

    test('a country taxing sales is not applicable, even with no writer', () {
      final c = _of('US', rows: [_row('US', const IssuingGateValue(supported: true, taxSystem: 'sales_tax'), key: 'gate')]);
      expect(c[CoverageOperation.vatFiling], const CoverageCell(CoverageStatus.notApplicable, 'sales_tax'));
    });
  });

  group('e-invoice', () {
    test('generation names the national format, or EN 16931 where no national platform is installed', () {
      expect(_of('IT', modules: const CountryModules(installed: true, channel: 'it_sdi', channelFormat: 'fatturaPa'))[
          CoverageOperation.einvoiceGeneration], const CoverageCell(CoverageStatus.testOnly, 'fatturaPa'));
      expect(_of('GB')[CoverageOperation.einvoiceGeneration], const CoverageCell(CoverageStatus.testOnly, 'en16931Ubl'));
    });

    test('a national connector is test only, or needs setup where this installation did not configure it', () {
      const it = CountryModules(installed: true, channel: 'it_sdi');
      expect(_of('IT', modules: it)[CoverageOperation.einvoiceTransmission].status, CoverageStatus.testOnly);
      expect(_of('IT', modules: it, configured: false)[CoverageOperation.einvoiceTransmission],
          const CoverageCell(CoverageStatus.needsSetup, 'it_sdi'));
    });

    test('a required national platform with no connector is unavailable, even with Peppol installed', () {
      final c = _of('RO', modules: const CountryModules(installed: true, crossBorderChannel: 'peppol'), rows: [
        _row('RO', const IssuingGateValue(supported: true, nationalChannelRequired: true), key: 'gate'),
      ]);
      expect(c[CoverageOperation.einvoiceTransmission], const CoverageCell(CoverageStatus.unavailable, 'national platform'));
    });

    test('a stated mandate goes through the cross-border connector, or is unavailable without one', () {
      final rows = [
        _row('DE', const MandateValue(duty: 'issue_all', from: '2028-01-01'), key: 'a'),
        _row('DE', const MandateValue(duty: 'receive_all', from: '2025-01-01'), key: 'b'),
      ];
      expect(_of('DE', modules: const CountryModules(installed: true, crossBorderChannel: 'peppol'), rows: rows)[
          CoverageOperation.einvoiceTransmission], const CoverageCell(CoverageStatus.testOnly, 'peppol, mandate from 2025-01-01'));
      expect(_of('DE', rows: rows)[CoverageOperation.einvoiceTransmission],
          const CoverageCell(CoverageStatus.unavailable, 'mandate from 2025-01-01'));
    });

    test('no mandate stated is unknown, not optional', () {
      final c = _of('GB', modules: const CountryModules(installed: true, crossBorderChannel: 'peppol'));
      expect(c[CoverageOperation.einvoiceTransmission].status, CoverageStatus.unknown);
    });
  });

  group('country-scoped records', () {
    const writer = CountryModules(installed: true, vatWriter: 'fr.vat_filing');
    CoverageCell vat(Map<CoverageOperation, CountryRecord> records, {EvidenceStanding? capability}) => _of('FR',
        modules: writer,
        records: records,
        evidence: {CoverageOperation.vatFiling: ?capability})[CoverageOperation.vatFiling];

    test('a production record of this country qualifies it, even where the capability at large went stale', () {
      expect(vat({CoverageOperation.vatFiling: _record(EvidenceStanding.production)}, capability: EvidenceStanding.stale).status,
          CoverageStatus.qualified);
    });

    test('a production record whose component moved on is stale, and names its release', () {
      expect(vat({CoverageOperation.vatFiling: _record(EvidenceStanding.stale)}),
          const CoverageCell(CoverageStatus.stale, 'fr.vat_filing, 2026.12.1 on production'));
    });

    test('a sandbox record stays test only', () {
      expect(vat({CoverageOperation.vatFiling: _record(EvidenceStanding.gated)}).status, CoverageStatus.testOnly);
    });

    test('a capability-wide production standing never qualifies a country', () {
      expect(vat(const {}, capability: EvidenceStanding.production).status, CoverageStatus.testOnly);
    });

    test('a record of another operation decides nothing here', () {
      expect(vat({CoverageOperation.archive: _record(EvidenceStanding.production)}).status, CoverageStatus.testOnly);
    });

    test('a record cannot lift an operation nothing installed carries', () {
      final c = _of('IE', rows: [_row('IE', _rate)], records: {CoverageOperation.vatFiling: _record(EvidenceStanding.production)});
      expect(c[CoverageOperation.vatFiling].status, CoverageStatus.unavailable);
    });
  });

  group('further operations', () {
    test('banking names the scheme, and the statement rules where a module reads the country\'s statements', () {
      expect(_of('FR', modules: const CountryModules(installed: true, bankingScheme: 'sepa', bankStatementRules: true))[
          CoverageOperation.banking], const CoverageCell(CoverageStatus.testOnly, 'sepa, statement rules'));
      expect(_of('FR')[CoverageOperation.banking].status, CoverageStatus.unknown);
    });

    test('the document format reads the mentions; a postal layout alone leaves it unknown', () {
      expect(_of('FR', modules: const CountryModules(installed: true, invoiceMentions: 'fr.invoice_mentions v1'))[
          CoverageOperation.documentFormat], const CoverageCell(CoverageStatus.testOnly, 'fr.invoice_mentions v1'));
      expect(_of('IE', modules: const CountryModules(installed: true, postalLayout: true))[CoverageOperation.documentFormat],
          const CoverageCell(CoverageStatus.unknown, 'postal layout only'));
    });

    test('the export names its format; the readable handover makes it not applicable; nothing stated is unknown', () {
      expect(_of('FR', modules: const CountryModules(installed: true, accountingFormat: 'fr.fec_format x'))[
          CoverageOperation.accountingExport], const CoverageCell(CoverageStatus.testOnly, 'fr.fec_format x'));
      expect(_of('GB', modules: const CountryModules(installed: true, readableHandover: true))[CoverageOperation.accountingExport],
          const CoverageCell(CoverageStatus.notApplicable, 'readable-handover'));
      expect(_of('IT')[CoverageOperation.accountingExport].status, CoverageStatus.unknown);
    });

    test('the archive names its module, or is unknown', () {
      expect(_of('DE', modules: const CountryModules(installed: true, archive: 'de.archive ao-146'))[CoverageOperation.archive],
          const CoverageCell(CoverageStatus.testOnly, 'de.archive ao-146'));
      expect(_of('IT')[CoverageOperation.archive].status, CoverageStatus.unknown);
    });

    test('holidays name the server rules before the open-data source; neither is unknown', () {
      expect(_of('FR', serverHolidays: true, holidaySource: 'national only')[CoverageOperation.holidays], const CoverageCell(CoverageStatus.testOnly, 'public_holidays, Nager.Date, national only'));
      expect(_of('FR', serverHolidays: true)[CoverageOperation.holidays],
          const CoverageCell(CoverageStatus.testOnly, 'public_holidays'));
      expect(_of('NZ')[CoverageOperation.holidays].status, CoverageStatus.unknown);
    });

    test('payments list the slip and the wallets; none is unknown, never optional', () {
      expect(_of('CH', modules: const CountryModules(installed: true, paymentMeans: ['ch.payment_slip v2']))[
          CoverageOperation.payments], const CoverageCell(CoverageStatus.testOnly, 'ch.payment_slip v2'));
      expect(_of('IT')[CoverageOperation.payments].status, CoverageStatus.unknown);
    });
  });

  group('counter', () {
    CounterRegistryRow r(String op, {bool supported = true, bool confirmed = false}) =>
        (operation: op, supported: supported, confirmed: confirmed);

    test('reads the registry per regime: no row unknown, a selling operation missing unavailable', () {
      final c = _of('ES', counter: {
        'none': [r('issue_receipt'), r('reconcile_tender'), r('correct_receipt', supported: false)],
        'register_required': [r('issue_receipt', supported: false), r('reconcile_tender', supported: false)],
      });
      expect(c[CoverageOperation.counterSale].status, CoverageStatus.testOnly);
      expect(c[CoverageOperation.fiscalCounterSale].status, CoverageStatus.unavailable);
      expect(_of('IE')[CoverageOperation.counterSale].status, CoverageStatus.unknown);
    });

    test('qualified only when every selling row is confirmed', () {
      final c = _of('DE', counter: {
        'none': [r('issue_receipt', confirmed: true), r('reconcile_tender', confirmed: true)],
        'register_required': [r('issue_receipt', confirmed: true), r('reconcile_tender')],
      });
      expect(c[CoverageOperation.counterSale].status, CoverageStatus.qualified);
      expect(c[CoverageOperation.fiscalCounterSale].status, CoverageStatus.testOnly);
    });
  });

  test('the reference column counts only the country\'s own rows', () {
    expect(_of('FR', rows: [_row('FR', _rate, confirmed: true), _row('*', _rate)]).reference, ReferenceConfirmation.all);
    expect(_of('FR', rows: [_row('FR', _rate, confirmed: true), _row('FR', _rate, key: 'x')]).reference,
        ReferenceConfirmation.partly);
    expect(_of('FR', rows: [_row('FR', _rate)]).reference, ReferenceConfirmation.none);
  });

  group('this build', () {
    test('every national module is a module country; a catalogue country without one is catalogue only', () {
      expect(installedModuleCountries, containsAll(['CA', 'CH', 'DE', 'ES', 'FR', 'GB', 'IE', 'IT', 'PL', 'RO', 'US']));
      final be = installedCountryCoverage('BE', const TaxReferenceSet([]));
      expect(be[CoverageOperation.vatFiling].status, CoverageStatus.catalogueOnly);
    });

    test('the further operations read the installed lists and the catalogue', () {
      final fr = installedModulesOf('FR');
      expect(fr.bankStatementRules, isTrue);
      expect(fr.accountingFormat, startsWith('fr.fec_format '));
      expect(fr.archive, startsWith('fr.archive '));
      expect(fr.paymentMeans, ['lydia', 'wero']);
      expect(installedModulesOf('CH').paymentMeans.single, startsWith('ch.payment_slip '));
      expect(installedModulesOf('GB').readableHandover, isTrue);
      expect(installedModulesOf('IE').invoiceMentions, isNull);
      expect(installedModulesOf('IE').postalLayout, isTrue);
      expect(installedModulesOf('NZ').bankingScheme, isNull);
    });

    test('a postal-only module (Ireland) has no writer; an unqualified channel (Poland) is test only', () {
      expect(installedModulesOf('IE').vatWriter, isNull);
      final pl = installedCountryCoverage('PL', const TaxReferenceSet([]));
      expect(pl[CoverageOperation.einvoiceTransmission], const CoverageCell(CoverageStatus.testOnly, 'pl_ksef'));
      expect(pl[CoverageOperation.einvoiceGeneration].detail, 'ksefFa3');
    });
  });
}
