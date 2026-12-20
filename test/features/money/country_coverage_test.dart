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
  Map<String, List<CounterRegistryRow>> counter = const {},
  bool? configured,
}) => countryCoverage(
  country: country,
  inCatalogue: inCatalogue,
  modules: modules,
  reference: TaxReferenceSet(rows),
  evidence: CoverageEvidence(standings: evidence, counter: counter, channelConfigured: configured),
);

void main() {
  test('a catalogue country with no installed module is catalogue only in every operation', () {
    final c = _of('BE', modules: const CountryModules(), rows: [_row('BE', _rate)]);
    expect(c.cells.values.map((v) => v.status).toSet(), {CoverageStatus.catalogueOnly});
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
          _of('FR', modules: writer, evidence: {CoverageOperation.vatFiling: EvidenceStanding.production})[CoverageOperation.vatFiling].status,
          CoverageStatus.qualified);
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

    test('a postal-only module (Ireland) has no writer; an unqualified channel (Poland) is test only', () {
      expect(installedModulesOf('IE').vatWriter, isNull);
      final pl = installedCountryCoverage('PL', const TaxReferenceSet([]));
      expect(pl[CoverageOperation.einvoiceTransmission], const CoverageCell(CoverageStatus.testOnly, 'pl_ksef'));
      expect(pl[CoverageOperation.einvoiceGeneration].detail, 'ksefFa3');
    });
  });
}
