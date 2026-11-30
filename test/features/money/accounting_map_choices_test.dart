// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4531 — what an accounting map can stand for: the records of the business.
// The tax key is derived from a rate by the rule the server applies
// (accounting_tax_key_at, pgTAP 625); the choices are the issuer's own
// chart, the rates in use, and the members, sites and suppliers.
import 'package:deskilo/features/money/domain/accounting_connection.dart';
import 'package:deskilo/features/money/domain/accounting_map_choices.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

BookMapping _mapping(String id, BookRole role, {String? qualifier, String site = 's1', DateTime? from, String account = 'a1'}) =>
    BookMapping(
      id: id,
      workspaceId: 'ws',
      issuerSiteId: site,
      role: role,
      qualifier: qualifier,
      accountId: account,
      effectiveFrom: from ?? DateTime.utc(2024),
      revision: 1,
    );

BookAccount _account(String id, String code, String name) => BookAccount(
  id: id,
  workspaceId: 'ws',
  issuerSiteId: 's1',
  code: code,
  name: name,
  type: AccountType.income,
  isPosting: true,
  origin: AccountOrigin.manual,
  revision: 1,
);

void main() {
  test('a rate has the key the server derives from it', () {
    String key(VatRate r, [String c = 'fr']) => taxMapKey(r, c);
    expect(key(const VatRate(id: 'a', label: 'Standard', percent: 20)), 'VAT|FR|taxed|20|1900');
    expect(key(const VatRate(id: 'b', label: 'Reduced', percent: 5.5, validFrom: '2014-01-01')), 'VAT|FR|taxed|5.5|2014');
    expect(key(const VatRate(id: 'c', label: 'QC', percent: 9.975, validFrom: '2013-01-01'), 'ca'), 'VAT|CA|taxed|9.975|2013');
    expect(key(const VatRate(id: 'd', label: 'Zero', percent: 0)), 'VAT|FR|zeroRated|0|1900');
    expect(key(const VatRate(id: 'e', label: 'Z', percent: 0, category: 'Z')), 'VAT|FR|zeroRated|0|1900');
    expect(key(const VatRate(id: 'f', label: 'Exempt', percent: 0, category: 'E')), 'VAT|FR|exempt|0|1900');
    expect(key(const VatRate(id: 'g', label: 'Outside', percent: 19, category: 'O')), 'VAT|FR|outOfScope|0|1900');
    for (final k in ['VAT|FR|taxed|20|1900', 'VAT|CA|taxed|9.975|2013', 'VAT|FR|exempt|0|1900']) {
      expect(accountingMapKeyValid(AccountingMapKind.tax, k), isTrue, reason: 'the derived key is one the server accepts');
    }
  });

  test('a rate renamed keeps its id and its key; a retired rate is not offered', () {
    const before = VatRate(id: 'r1', label: 'Standard', percent: 20);
    const renamed = VatRate(id: 'r1', label: 'Taux normal', percent: 20);
    expect(rateChoices([before], 'FR').single.key, rateChoices([renamed], 'FR').single.key);
    expect(rateChoices([before], 'FR').single.localId, rateChoices([renamed], 'FR').single.localId);
    expect(rateChoices([renamed], 'FR').single.name, 'Taux normal');
    expect(rateChoices(const [VatRate(id: 'r2', label: 'Old', percent: 19, active: false)], 'FR'), isEmpty);
  });

  test('the chart choices are the issuer\'s roles, the latest version of each, with their account', () {
    final choices = chartChoices(
      mappings: [
        _mapping('m-old', BookRole.revenue, from: DateTime.utc(2023)),
        _mapping('m-new', BookRole.revenue, from: DateTime.utc(2025), account: 'a2'),
        _mapping('m-std', BookRole.revenue, qualifier: 'standard'),
        _mapping('m-bank', BookRole.bank),
        _mapping('m-other', BookRole.customers, site: 's2'),
      ],
      accounts: [_account('a1', '706000', 'Services'), _account('a2', '707000', 'Goods')],
      issuerSiteId: 's1',
    );
    expect(choices.map((c) => c.key), ['bank', 'revenue', 'revenue:standard']);
    expect(choices.firstWhere((c) => c.key == 'revenue').localId, 'm-new');
    expect(choices.firstWhere((c) => c.key == 'revenue').detail, '707000 Goods');
    expect(choices.any((c) => c.localId == 'm-other'), isFalse, reason: 'another issuer\'s chart is not offered');
  });

  test('each kind offers its own records; an item map stands for a revenue role', () {
    final all = AccountingMapChoices(
      chart: chartChoices(
        mappings: [_mapping('m1', BookRole.revenue), _mapping('m2', BookRole.bank)],
        accounts: const [],
        issuerSiteId: 's1',
      ),
      rates: rateChoices(const [VatRate(id: 'r1', label: 'Standard', percent: 20)], 'FR'),
      members: partyChoices(MapChoiceGroup.member, {'u1': 'Ana'}),
      sites: partyChoices(MapChoiceGroup.site, {'s1': 'Studio'}),
      suppliers: partyChoices(MapChoiceGroup.supplier, {'p1': 'Paper Ltd'}),
    );
    expect(all.forKind(AccountingMapKind.account).map((c) => c.key), ['bank', 'revenue']);
    expect(all.forKind(AccountingMapKind.item).map((c) => c.key), ['revenue']);
    expect(all.forKind(AccountingMapKind.tax).single.localId, 'r1');
    expect(all.forKind(AccountingMapKind.party).map((c) => c.key), ['member:u1', 'site:s1', 'supplier:p1']);
    expect(all.find(AccountingMapKind.tax, 'r1')?.name, 'Standard');
    expect(all.find(AccountingMapKind.tax, 'u1'), isNull, reason: 'a record of another list is not this kind\'s');
    expect(all.named('p1')?.name, 'Paper Ltd');
    expect(all.named(null), isNull);
  });

  test('only the suppliers in use are offered', () {
    const active = Supplier(id: 'p1', number: '1', name: 'Paper Ltd');
    const archived = Supplier(id: 'p2', number: '2', name: 'Old Ink', status: SupplierStatus.archived);
    expect(activeSupplierNames([active, archived]), {'p1': 'Paper Ltd'});
  });

  test('a map says which record it stands for and what became of it', () {
    AccountingMap read(Map<String, Object?> extra) => AccountingMap.fromJson({
      'id': 'm', 'kind': 'tax', 'key': 'VAT|FR|taxed|20|1900', 'remote_code': 'FR_200', ...extra,
    });
    expect(read({'local_id': 'r1', 'local_state': 'ok'}).localState, AccountingMapLocalState.ok);
    expect(read({'local_id': 'r1', 'local_state': 'retired'}).localState.needsRemap, isTrue);
    expect(read({'local_id': 'r1', 'local_state': 'gone'}).localState, AccountingMapLocalState.gone);
    expect(read({'local_state': 'unlinked'}).localId, isNull);
    expect(read({}).localState, AccountingMapLocalState.unlinked, reason: 'a server that says nothing links no map');
    final future = read({'local_id': 'r1', 'local_state': 'archived'}).localState;
    expect(future, AccountingMapLocalState.unknown, reason: 'a state this build does not know is not read as a known one');
    expect(future.needsRemap, isFalse, reason: 'and it allows no action');
    expect(AccountingMapLocalState.ok.needsRemap, isFalse);
  });
}
