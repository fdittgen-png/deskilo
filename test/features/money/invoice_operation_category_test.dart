// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a French invoice says of the category of the operation: goods, services or both, by what its lines are, and
// nothing where a line does not say it. Asked of the printed document's own data, as every way of printing reads it.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

const _services = "Catégorie de l'opération : prestation de services.";
const _goods = "Catégorie de l'opération : livraison de biens.";
const _both = "Catégorie de l'opération : livraison de biens et prestation de services.";

/// A line of a monthly invoice, as the server freezes it: a kind and an amount.
Map<String, Object?> _monthly(String kind, [int cents = 12000]) => {
  'kind': kind,
  'label': 'A line',
  'amount_cents': cents,
  'vat_percent': cents < 0 ? 0 : 20,
};

/// A line of an invoice written by hand, as the server freezes it, supplying [supply].
Map<String, Object?> _written(String supply, {int sign = 1, String credits = '', Map<String, Object?>? deposit}) => {
  'kind': 'service',
  'label': 'A line',
  'amount_cents': 12000 * sign,
  'vat_percent': 20,
  'vat_category': 'S',
  'supply': supply,
  'commercial': {
    'version': 1,
    'line_id': 'line-$supply-$sign',
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': '1',
    'unit': {'code': 'piece', 'label': 'piece', 'un_ece_code': 'C62'},
    'unit_price': {'amount': '120', 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
    'supply': supply,
    'tax_facts': const <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '${10000 * sign}',
      'tax_minor': '${2000 * sign}',
      'gross_minor': '${12000 * sign}',
    },
    'deposit': ?deposit,
  },
};

/// A line typed freely on which a person answered that it sells [sells].
Map<String, Object?> _answered(String sells) {
  final line = _written('general');
  return {...line, 'commercial': {...line['commercial']! as Map<String, Object?>, 'sells': sells}};
}

/// The special mentions the paper of an invoice of [lines] carries, '' when it has none.
String _printed(
  List<Map<String, Object?>> lines, {
  String country = 'FR',
  String regime = 'vat_registered',
  String kind = 'full',
  String? creditOf,
}) {
  final invoice = Invoice.fromRow({
    'id': 'i',
    'workspace_id': 'w',
    'member_id': 'm',
    'number': 'F-1',
    'issued_at': '2026-12-01T09:00:00Z',
    'title': 'F-1',
    'kind': kind,
    'lines': lines,
    'total_cents': lines.fold(0, (sum, l) => sum + (l['amount_cents']! as int)),
    'currency': 'EUR',
    'member_name': 'B',
    'member_address': '',
    'workspace_name': 'W',
    'workspace_address': '',
    'issuer_name': 'I',
    'signature': 'f' * 64,
    'credit_of_invoice_id': creditOf,
    'parties': {
      'seller': {'name': 'W', 'country': country, 'vat_regime': regime},
      'buyer': {'name': 'B', 'country': country},
    },
  }, clock: (at) => at);
  final data = invoiceReportData(
    const ReportStrings(),
    invoice,
    proforma: false,
    copy: false,
    reference: ActiveTaxReference.current,
  );
  return '${data['special_mentions'] ?? ''}';
}

void main() {
  test('only goods', () => expect(_printed([_written('goods')]), _goods));

  test('only services', () {
    expect(_printed([_written('property')]), _services);
    expect(_printed([_monthly('subscription'), _monthly('overage')]), _services);
  });

  test('goods and services', () => expect(_printed([_written('goods'), _written('property')]), _both));

  test('a freely typed line, alone or beside goods: no sentence', () {
    expect(_printed([_written('general')]), isEmpty);
    expect(_printed([_written('goods'), _written('general')]), isEmpty);
  });

  test('a typed line says what a person answered, beside a service both', () {
    expect(_printed([_answered('goods')]), _goods);
    expect(_printed([_answered('service')]), _services);
    expect(_printed([_answered('goods'), _written('property')]), _both);
    expect(_printed([_answered('a word of a newer server')]), isEmpty);
  });

  test('a line of the month says it where the server did', () {
    final sold = {..._monthly('service'), 'sells': 'goods'}, served = {..._monthly('service'), 'sells': 'service'};
    expect(_printed([sold]), _goods);
    expect(_printed([_monthly('desk'), sold]), _both);
    expect(_printed([_monthly('desk'), served]), _services);
  });

  test('the answer changes nothing else on the paper: amounts, tax and the sentence of the day it falls due', () {
    Map<String, Object?> paper(String? sells) {
      final line = dueLine('general', 60000, 20, '2026-12-27');
      final facts = (line.commercial! as CommercialLineV1).toJson();
      final data = {
        ...invoiceReportData(
          const ReportStrings(),
          dueInvoice('F-1', DateTime(2026, 12, 27), [dueLine('goods', 60000, 20, '2026-12-27'), line.copyWith(commercial: commercialLineFromSnapshot({...facts, 'sells': ?sells}))]),
          proforma: false, copy: false, reference: ActiveTaxReference.current,
          workspace: const Workspace(
            id: 'ws', name: 'W', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '',
            defaultLocale: 'fr', environment: 'prod', vatRegime: 'vat_registered',
          ),
        ),
      };
      // the category is the one sentence that may differ
      data['special_mentions'] = '${data['special_mentions'] ?? ''}'.split('\n').where((l) => !l.startsWith('Catégorie')).join('\n');
      return data;
    }

    final unanswered = paper(null);
    expect(unanswered['vat_exigibility_mention'], startsWith('TVA sur les prestations de services'));
    expect('${paper('goods')}', '$unanswered');
    expect('${paper('service')}', '$unanswered');
  });

  test('an adjustment follows the other lines, and alone it says nothing', () {
    final adjustment = _monthly('adjustment', 50);
    expect(_printed([_written('goods'), adjustment]), _goods);
    expect(_printed([_monthly('subscription'), adjustment]), _services);
    expect(_printed([_written('goods'), _written('property'), adjustment]), _both);
    expect(_printed([adjustment]), isEmpty);
  });

  test('a monthly invoice says services, and nothing with something from the catalogue', () {
    expect(_printed([_monthly('subscription'), _monthly('desk'), _monthly('package')]), _services);
    expect(_printed([_monthly('subscription'), _monthly('service')]), isEmpty);
  });

  test('a payment changes nothing', () {
    expect(_printed([_monthly('subscription'), _monthly('payment', -5000)]), _services);
    expect(_printed([_written('goods'), _monthly('expense', -500)]), _goods);
  });

  test('a credit note says what it takes back', () {
    expect(_printed([_written('goods', sign: -1, credits: 'line-goods-1')], creditOf: 'i0'), _goods);
    expect(_printed([_monthly('subscription', -12000)], creditOf: 'i0'), _services);
  });

  test('a regrouped invoice says what the invoices in it billed', () {
    final carried = [
      {..._written('goods'), 'source_number': 'F-0', 'source_id': 'i0'},
      {..._monthly('subscription'), 'source_number': 'F-1', 'source_id': 'i1'},
    ];
    expect(_printed(carried, kind: 'settlement'), _both);
  });

  test('a deposit says what it was asked for', () {
    expect(_printed([_written('general', deposit: {'role': 'asked', 'for': 'goods'})]), _goods);
    expect(_printed([_written('general', deposit: {'role': 'asked', 'for': 'service'})]), _services);
    expect(_printed([_written('general', deposit: {'role': 'asked'})]), isEmpty);
  });

  test('a French business without VAT, and other countries, print what they printed', () {
    for (final lines in [
      [_written('goods')],
      [_monthly('subscription')],
      [_written('goods'), _written('property')],
    ]) {
      for (final regime in ['not_subject', 'exempt']) {
        expect(_printed(lines, regime: regime), isNot(contains('Catégorie')), reason: regime);
      }
      for (final country in ['IT', 'ES', 'DE']) {
        expect(_printed(lines, country: country), isEmpty, reason: country);
      }
    }
  });
}
