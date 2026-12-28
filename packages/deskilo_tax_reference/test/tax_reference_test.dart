// SPDX-License-Identifier: AGPL-3.0-or-later
// #3401 -- the data model stands alone: a set resolves a row by date and its
// revision changes with the rows. The detailed tests stay in the application.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:test/test.dart';

void main() {
  test('an empty set has a stable revision and no rows', () {
    const empty = TaxReferenceSet([]);
    expect(empty.rows, isEmpty);
    expect(empty.revision, const TaxReferenceSet([]).revision);
  });

  test('#3637 a deposit is invoiced only where a country row in force says so', () {
    Map<String, Object?> row(String country, {bool supported = true, String? validTo}) => {
          'domain': 'issuing_gate', 'country': country, 'key': 'appointment_deposit', 'valid_from': '1900-01-01',
          'valid_to': validTo,
          'value': {'supported': supported, 'requires_tax_number': false, 'national_channel_required': false},
          'source': 'test', 'confirmed': true,
        };
    final set = TaxReferenceSet.parse([row('FR'), row('ES', supported: false), row('IT', validTo: '2000-01-01')]);
    final received = TaxReferenceSet.parse([{...row('ES'), 'key': 'order_deposit_received'}, {...row('FR'), 'key': 'quote_deposit'}]);
    expect([for (final c in ['ES', 'FR', 'BE']) received.receivedDepositSupported(c)], [true, true, false]);
    expect([for (final c in ['ES', 'FR', 'BE']) received.depositOnlyReceived(c)], [true, false, false]);
    expect(set.depositInvoiceSupported('fr'), isTrue);
    expect(set.depositInvoiceSupported('DE'), isFalse, reason: 'no row: no deposit');
    expect(set.depositInvoiceSupported('ES'), isFalse, reason: 'a row that says no');
    expect(set.depositInvoiceSupported('IT', asOf: '2026-12-14'), isFalse, reason: 'a version no longer in force');
  });

  test('#3637 the treatment a country suggests for a kept deposit, returned where none is named', () {
    Map<String, Object?> row(String country, String key, {bool supported = true}) => {
          'domain': 'issuing_gate', 'country': country, 'key': key, 'valid_from': '1900-01-01', 'valid_to': null,
          'value': {'supported': supported, 'requires_tax_number': false, 'national_channel_required': false},
          'source': 'test', 'confirmed': true,
        };
    final set = TaxReferenceSet.parse([
      row('GB', 'appointment_deposit_kept_invoiced'),
      row('FR', 'appointment_deposit_kept_indemnity'),
      row('ES', 'appointment_deposit_kept_invoiced', supported: false),
    ]);
    expect(set.keptDepositSuggestion('GB'), 'kept_invoiced');
    expect(set.keptDepositSuggestion('fr'), 'indemnity');
    expect(set.keptDepositSuggestion('ES'), 'returned', reason: 'a row that says no suggests nothing');
    expect(set.keptDepositSuggestion('DE'), 'returned', reason: 'no row: returned');
  });

  test('a part paid in advance keeps its rate only where the country says so', () {
    Map<String, Object?> row(String country, String key, {bool supported = true}) => {
          'domain': 'issuing_gate', 'country': country, 'key': key, 'valid_from': '1900-01-01', 'valid_to': null,
          'value': {'supported': supported, 'requires_tax_number': false, 'national_channel_required': false},
          'source': 'test', 'confirmed': true,
        };
    final set = TaxReferenceSet.parse([
      row('GB', 'quote_deposit_rate_kept'), row('DE', 'quote_deposit'), row('ES', 'quote_deposit_rate_kept', supported: false),
    ]);
    expect([for (final country in ['gb', 'DE', 'ES', 'IT']) set.depositRateKept(country)], [true, false, false, false]);
  });

  test('a deposit is arrhes only where the country says so', () {
    Map<String, Object?> row(String country, {bool supported = true}) => {
          'domain': 'issuing_gate', 'country': country, 'key': 'appointment_deposit_arrhes', 'valid_from': '1900-01-01',
          'valid_to': null,
          'value': {'supported': supported, 'requires_tax_number': false, 'national_channel_required': false},
          'source': 'test', 'confirmed': true,
        };
    final set = TaxReferenceSet.parse([row('FR'), row('ES', supported: false)]);
    expect(set.depositIsArrhes('fr'), isTrue);
    expect(set.depositIsArrhes('GB'), isFalse, reason: 'no row: an ordinary deposit');
    expect(set.depositIsArrhes('ES'), isFalse, reason: 'a row that says no');
  });

  test('a withdrawal period keeps its days and who confirmed them and when', () {
    const value = {'days': 14, 'dated_class_excepted': true, 'confirmed_by': 'A. Lawyer', 'confirmed_on': '2026-12-01'};
    final set = TaxReferenceSet.parse([
      {'domain': 'withdrawal_period', 'country': 'ZZ', 'key': 'online_pass', 'valid_from': '2026-01-01', 'valid_to': null,
        'value': value, 'source': 'test', 'confirmed': true},
    ]);
    expect(set.rows.single.value, isA<WithdrawalPeriodValue>());
    expect(set.rows.single.value.toJson(), value);
  });

  test('the day the tax on goods falls due is written only where a country dates goods apart', () {
    const apart = TaxPointValue(standard: 'receipt', invoiceOption: true, cashOption: false, goods: 'delivery');
    const one = TaxPointValue(standard: 'receipt', invoiceOption: true, cashOption: false);
    expect(apart.toJson()['goods'], 'delivery');
    expect(one.toJson().containsKey('goods'), isFalse);
    final read = TaxValue.parse(TaxDomain.taxPoint, JsonReader(apart.toJson(), context: 'tax_reference'));
    expect((read as TaxPointValue).goods, 'delivery');
    expect((TaxValue.parse(TaxDomain.taxPoint, JsonReader(one.toJson(), context: 'tax_reference')) as TaxPointValue).goods, isEmpty);
  });
}
