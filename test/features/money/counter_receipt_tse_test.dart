// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German receipt carries what its TSE signed (AEAO zu § 146a Nr. 2.4.4) as the TSE returned it, and its QR
// code; during an outage (Nr. 1.14.2) the mark of the failure and no transaction number. A receipt outside Germany
// carries none and prints as before.
import 'dart:convert';

import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_receipt_tse.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/presentation/till_tse_lines.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';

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
    expect(tse.timeStart, DateTime.utc(2026, 12, 3, 14, 13, 20));
    expect(tse.signature, _signed['signature']);
  });

  test('it prints every value the decree names, in German, uncut', () {
    final lines = tseReceiptLines(
      _de,
      CounterReceiptDocument.decode(_frozen(_signed)).tse!,
    );
    expect(lines, [
      'TSE-Transaktion: 42',
      'Start: 2026-12-03T14:13:20.000Z',
      'Ende: 2026-12-03T14:13:22.000Z',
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
}
