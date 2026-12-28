// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German receipt carries what its TSE signed (AEAO zu § 146a Nr. 2.4.4) as the TSE returned it, and its QR
// code; during an outage (Nr. 1.14.2) the mark of the failure and no transaction number. A receipt outside Germany
// carries none and prints as before.
import 'dart:convert';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_book.dart' show CounterBookTender;
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_receipt_tse.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/presentation/counter_receipt_view.dart' show counterReceiptText;
import 'package:deskilo/features/money/presentation/till_tse_lines.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart' show counterReceiptPrint;
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _de = AppLocalizationsDe();

/// The block the finalize freezes for a signed sale (migration 1067, counter_tse_block).
const _signed = {
  'state': 'signed',
  'tx_id': '00000000-0000-4000-8000-000000000501',
  'number': 42,
  'time_start': '2026-12-03T14:13:20+00:00',
  'time_end': '2026-12-03T14:13:22+00:00',
  'signature':
      'MEUCIQDx3B0qk8r7oGfhyAjmGvwm1o/2Nq9QzMCXQGp6zN7pPgIgTnVyIGVpbiBUZXN0',
  'signature_counter': 101,
  'algorithm': 'ecdsa-plain-SHA256',
  'public_key': 'cHVibGlj',
  'tss_serial_number': 'a1b2c3d4e5',
  'client_serial_number': 'deskilo-till-1',
  'qr_code_data': 'V0;deskilo-till-1;Kassenbeleg-V1;Beleg^2.38_0.00_0.00_0.00_0.00^2.38:Bar;42;101;2026-12-03T14:13:20.000Z',
};

Map<String, Object?> _frozen(Object? tse) => {
  'version': 1,
  'number': 'K-1',
  'currency': 'EUR',
  'price_basis': 'gross',
  'issued_at': '2026-12-03T14:13:22Z',
  'lines': <Object>[],
  'totals': {'net_minor': '0', 'tax_minor': '0', 'gross_minor': '0'},
  'operation': {'country': 'DE'},
  'tse': ?tse,
};

ReceiptPrint _print(List<String> fiscal, String qr) => ReceiptPrint(
  business: 'Bäckerei',
  title: 'Beleg K-1',
  issuedAt: '03.12.2026 15:13',
  lines: const [],
  totalLabel: 'Summe',
  total: '2,38 €',
  taxLabel: '',
  tax: '',
  tenders: const [],
  fiscal: fiscal,
  qr: qr,
);

void main() {
  test('a signed receipt reads its TSE values as the TSE returned them', () {
    final tse = CounterReceiptDocument.decode(_frozen(_signed)).tse!;
    expect(tse.signed, isTrue);
    expect(
      [tse.number, tse.signatureCounter, tse.tssSerial, tse.clientSerial],
      [42, 101, 'a1b2c3d4e5', 'deskilo-till-1'],
    );
    expect(tse.timeStart, '2026-12-03T14:13:20+00:00');
    expect(tse.signature, _signed['signature']);
  });

  test('it prints every value the decree names, in German, uncut', () {
    final lines = tseReceiptLines(
      _de,
      CounterReceiptDocument.decode(_frozen(_signed)).tse!,
    );
    expect(lines, [
      'TSE-Transaktion: 42',
      'Start: 2026-12-03T14:13:20+00:00',
      'Ende: 2026-12-03T14:13:22+00:00',
      'Signaturzähler: 101',
      'Signatur: ${_signed['signature']}',
      'TSE-Seriennummer: a1b2c3d4e5',
      'Kassen-Seriennummer: deskilo-till-1',
    ]);
  });

  test(
    'during an outage the receipt is marked and carries no transaction number',
    () {
      final tse = CounterReceiptDocument.decode(
        _frozen({'state': 'failed', 'tx_id': 'x', 'failure': 'unreachable'}),
      ).tse!;
      expect(
        [tse.signed, tse.number, tse.failure],
        [false, null, 'unreachable'],
      );
      expect(tseReceiptLines(_de, tse), [_de.tillTseFailed]);
    },
  );

  test('a receipt outside Germany carries no TSE block', () {
    expect(CounterReceiptDocument.decode(_frozen(null)).tse, isNull);
    expect(CounterReceiptTse.read('not a block'), isNull);
  });

  test('the printed bytes carry the TSE lines and the QR code; without them nothing is added', () {
    final lines = tseReceiptLines(
      _de,
      CounterReceiptDocument.decode(_frozen(_signed)).tse!,
    );
    final signed = encodeReceipt(
      _print(lines, _signed['qr_code_data']! as String),
      const EscposProfile(),
    );
    final text = latin1.decode(signed, allowInvalid: true);
    expect(text, contains('TSE-Transaktion: 42'));
    expect(text, contains('Signaturz'));
    expect(text, contains(_signed['qr_code_data']));
    final plain = encodeReceipt(_print(const [], ''), const EscposProfile());
    expect(latin1.decode(plain, allowInvalid: true), isNot(contains('TSE')));
  });

  test('a payment of an invoice and the one given back print the invoice, the amount and the TSE lines, and no tax', () async {
    await initializeDateFormatting('de');
    const format = AppFormat(locale: 'de', currencyCode: 'EUR');
    Map<String, Object?> payment(Map<String, Object?> more) => {
      'version': 1,
      'number': 'K-9',
      'kind': 'payment',
      'currency': 'EUR',
      'issued_at': '2026-12-03T14:13:22Z',
      'totals': {'total_minor': '3000', 'tax_minor': '0', 'currency': 'EUR'},
      'operation': {'country': 'DE'},
      'tse': _signed,
      ...more,
    };
    const paid = [CounterBookTender(id: 't', part: 1, kind: 'cash', amountMinor: 3000, state: 'accepted')];
    final taken = CounterReceiptDocument.decode(payment({'settles': {'invoice_number': 'R-7'}}), paid: paid);
    final back = CounterReceiptDocument.decode(
        payment({'reverses': {'invoice_number': 'R-7'}, 'corrects': {'receipt_id': 'r', 'number': 'K-8', 'reason': ''}}), paid: paid);
    for (final (doc, label, minor) in [
      (taken, _de.tillReceiptPaysInvoice('R-7'), 3000),
      (back, _de.tillReceiptPaymentBack('R-7'), -3000),
    ]) {
      expect(doc.disagreements, isEmpty);
      final amount = format.moneyIn('EUR').formatMinor(minor);
      final print = counterReceiptPrint(_de, format, doc, business: 'Bäckerei', copy: null);
      expect([print.lines.single.label, print.lines.single.amount, print.total, print.tenders.single.amount], [label, amount, amount, amount]);
      expect([print.taxLabel, print.tax], ['', '']);
      expect(print.fiscal, contains('TSE-Transaktion: 42'));
      final shared = counterReceiptText(_de, format, doc);
      expect(shared, allOf(contains(label), contains(amount), contains('TSE-Transaktion: 42')));
    }
    expect(counterReceiptPrint(_de, format, back, business: 'B', copy: null).lines.single.detail, _de.tillReceiptCorrects('K-8'));
  });

  test('B6: the view, the share, the first print and a copy carry the same TSE lines and QR data, from one builder', () async {
    await initializeDateFormatting('de');
    const format = AppFormat(locale: 'de', currencyCode: 'EUR');
    for (final tse in [_signed, {'state': 'failed', 'tx_id': 'x', 'failure': 'unreachable'}]) {
      final doc = CounterReceiptDocument.decode(_frozen(tse));
      final first = counterReceiptPrint(_de, format, doc, business: 'Bäckerei', copy: null);
      final copy = counterReceiptPrint(_de, format, doc, business: 'Bäckerei', copy: 1);
      final shared = counterReceiptText(_de, format, doc);
      expect(first.fiscal, isNotEmpty);
      expect(copy.fiscal, first.fiscal);
      expect(copy.qr, first.qr);
      for (final line in [...first.fiscal, if (first.qr.isNotEmpty) first.qr]) {
        expect(shared, contains(line), reason: 'the view and the share say what the print says: $line');
      }
    }
  });
}
