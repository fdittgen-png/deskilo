// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German till receipt, from its frozen document to its printed bytes, byte-identical to its golden: the
// business, the issue date and time, each line with its quantity, the amount, the tax by rate and the payment, and the
// TSE block as the TSE returned it (AEAO zu § 146a Nr. 2.4.4: transaction number, start and end, signature counter and
// value, the serial numbers of the TSE and of the till) with the DSFinV-K QR code (Nr. 2.4.5); and the same sale during
// an outage (Nr. 1.14.2): the failure and the start of the outage, no transaction number, no QR code. The receipt is
// the one printed from the frozen document (the receipt view, its share and every copy: counterReceiptPrint, German
// words), encoded at 80 mm. B6 -- the first print right after the sale goes through the same builder from the same frozen
// document: printed by the till's print panel it carries the TSE lines and the QR code (or the outage), byte-identical to
// its own golden, and its second print is byte-identical to the copy's golden above. Regenerate a golden only when the receipt is MEANT to change:
// `--dart-define=WRITE_GOLDEN=true`, and say so.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_receipt_printer_overrides.dart';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart' show appFormatProvider;
import 'package:deskilo/core/i18n/format_prefs.dart' show ClockPref;
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/counter_book.dart' show CounterBookTender;
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart' show TillTotals;
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:deskilo/features/money/domain/till_sold.dart';
import 'package:deskilo/features/money/presentation/till_print_panel.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _write = bool.fromEnvironment('WRITE_GOLDEN');
final _de = AppLocalizationsDe();
const _format = AppFormat(locale: 'de', currencyCode: 'EUR', clock: ClockPref.h24);

/// The block the finalize freezes for a signed sale (counter_tse_block), the values as the TSE returned them.
const _signed = <String, Object?>{
  'state': 'signed',
  'tx_id': '00000000-0000-4000-8000-000000000501',
  'number': 4711,
  'time_start': '2026-12-03T14:13:20+00:00',
  'time_end': '2026-12-03T14:13:22+00:00',
  'signature': 'MEUCIQDx3B0qk8r7oGfhyAjmGvwm1o/2Nq9QzMCXQGp6zN7pPgIgTnVyIGVpbiBUZXN0',
  'signature_counter': 1021,
  'algorithm': 'ecdsa-plain-SHA256',
  'public_key': 'cHVibGlj',
  'tss_serial_number': 'a1b2c3d4e5f60718293a4b5c6d7e8f90',
  'client_serial_number': 'deskilo-till-1',
  'qr_code_data': 'V0;deskilo-till-1;Kassenbeleg-V1;Beleg^3.57_0.00_0.00_0.00_0.00^3.57:Bar;4711;1021;'
      '2026-12-03T14:13:20.000Z;2026-12-03T14:13:22.000Z;ecdsa-plain-SHA256;unixTime;'
      'MEUCIQDx3B0qk8r7oGfhyAjmGvwm1o/2Nq9QzMCXQGp6zN7pPgIgTnVyIGVpbiBUZXN0;cHVibGlj',
  'start_recorded_at': '2026-12-03T14:12:58+00:00',
};

/// The same sale during an outage: the failure, and when its outage started (#4932).
const _outage = <String, Object?>{
  'state': 'failed',
  'tx_id': '00000000-0000-4000-8000-000000000502',
  'failure': 'unreachable',
  'outage_started_at': '2026-12-03T13:05:00+00:00',
  'start_recorded_at': '2026-12-03T14:12:58+00:00',
};

Map<String, Object?> _line(String label, String gross, String net, String tax) => {
  'kind': 'goods',
  'label': label,
  'quantity': 1,
  'vat_percent': 19,
  'commercial': {
    'version': 1,
    'quantity': '1',
    'unit': {'label': 'Stück'},
    'amounts': {'currency': 'EUR', 'net_minor': net, 'tax_minor': tax, 'gross_minor': gross},
  },
};

Map<String, Object?> _frozen(Map<String, Object?> tse) => {
  'version': 1,
  'number': 'K-00042',
  'currency': 'EUR',
  'price_basis': 'gross',
  'issued_at': '2026-12-03T14:13:22Z',
  'lines': [_line('Brot', '238', '200', '38'), _line('Brötchen', '119', '100', '19')],
  'totals': {'net_minor': '300', 'tax_minor': '57', 'gross_minor': '357', 'currency': 'EUR'},
  'tax_breakdown': const <Object?>[],
  'operation': {'country': 'DE', 'operation': 'issue_receipt', 'regime': 'register_required', 'adapter': 'fiskaly_sign_de_v2'},
  'tse': tse,
};

const _business = 'Bäckerei Sonnenschein, Hauptstraße 1, 04109 Leipzig';

CounterReceiptDocument _doc(Map<String, Object?> tse) => CounterReceiptDocument.decode(_frozen(tse), paid: const [
  CounterBookTender(id: 't1', part: 1, kind: 'cash', amountMinor: 357, state: 'accepted', cashGivenMinor: 500, changeMinor: 143),
]);

Uint8List _roll(Map<String, Object?> tse, {int? copy = 1}) =>
    encodeReceipt(counterReceiptPrint(_de, _format, _doc(tse), business: _business, copy: copy), const EscposProfile());

/// The Demo's till answering the German sale's frozen receipt, as the server's read does.
class _GermanTill extends DemoTill {
  _GermanTill(this.signedOrFailed) : super(country: 'DE', currency: 'EUR', vatPercent: 19);

  final Map<String, Object?> signedOrFailed;

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) async => _doc(signedOrFailed);

  /// The server counts the first copy of this receipt.
  @override
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId}) async => 1;
}

const _settings = TillPrinterSettings(host: 'printer.local');

/// The till's print panel after the sale [tse] was made: the first print, then a second (the copy the till counts).
Future<List<Uint8List>> _printedByTheTill(WidgetTester tester, Map<String, Object?> tse) async {
  final printer = DemoReceiptPrinter();
  await pumpApp(
    tester,
    const Scaffold(
      body: TillPrintPanel(
        sold: TillSold(receiptId: 'r-de', number: 'K-00042', totals: TillTotals(netMinor: 300, taxMinor: 57, grossMinor: 357, currency: 'EUR')),
        cash: false,
      ),
    ),
    locale: const Locale('de'),
    size: const Size(1024, 768),
    overrides: [
      ...standardTestOverrides(pinFormats: false),
      appFormatProvider.overrideWithValue(_format),
      tillPortProvider.overrideWithValue(_GermanTill(tse)),
      tillPrinterOnProvider.overrideWithValue(true),
      tillPrinterStoreProvider.overrideWithValue(DemoTillPrinterStore(_settings)),
      receiptSenderProvider.overrideWith((ref, s) => printer),
      tillBusinessProvider.overrideWithValue((id: 'ws', name: _business)),
    ],
  );
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(find.byKey(const ValueKey('till-print')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.tap(find.byKey(const ValueKey('till-print-copy')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return [for (final j in printer.jobs) Uint8List.fromList(j)];
}

String _hex(Uint8List bytes) {
  final b = StringBuffer();
  for (var i = 0; i < bytes.length; i += 16) {
    b.writeln(bytes.sublist(i, i + 16 > bytes.length ? bytes.length : i + 16).map((x) => x.toRadixString(16).padLeft(2, '0')).join(' '));
  }
  return b.toString();
}

void _golden(String name, Uint8List bytes) {
  final file = File('test/features/money/goldens/$name.hex');
  if (_write) file.writeAsStringSync(_hex(bytes));
  expect(_hex(bytes), file.readAsStringSync(), reason: '$name changed: the receipt is not byte-identical to its golden');
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('de');
    WorkspaceTime.install('Europe/Berlin');
  });
  tearDownAll(WorkspaceTime.reset);

  test('a signed German receipt carries every TSE value as returned, and its QR code: byte-identical', () {
    final bytes = _roll(_signed);
    final text = latin1.decode(bytes, allowInvalid: true);
    for (final value in [
      'TSE-Transaktion: 4711',
      'Start: 2026-12-03T14:13:20+00:00',
      'Ende: 2026-12-03T14:13:22+00:00',
      'Signaturz',
      'a1b2c3d4e5f60718293a4b5c6d7e8f90',
      'deskilo-till-1',
      'Brot',
      _signed['qr_code_data']! as String,
    ]) {
      expect(text, contains(value), reason: value);
    }
    _golden('receipt_escpos_80_tse_de', bytes);
  });

  test('the same sale during an outage: the failure and its start, no number and no QR code: byte-identical', () {
    final bytes = _roll(_outage);
    final text = latin1.decode(bytes, allowInvalid: true);
    expect(text, isNot(contains('TSE-Transaktion')));
    expect(text, isNot(contains('V0;')));
    expect(text, contains(_de.tillTseFailed.substring(0, 6)));
    _golden('receipt_escpos_80_tse_de_outage', bytes);
  });

  for (final (name, tse) in [('receipt_escpos_80_tse_de', _signed), ('receipt_escpos_80_tse_de_outage', _outage)]) {
    testWidgets('B6: the till prints the sale right after it from the frozen receipt, byte-identical ($name)', (tester) async {
      final jobs = await _printedByTheTill(tester, tse);
      expect(jobs, hasLength(2), reason: 'the first print, then the copy');
      expect(jobs.first, _roll(tse, copy: null), reason: 'the first print is the one builder\'s, from the frozen document');
      _golden('${name}_first', jobs.first);
      final first = latin1.decode(jobs.first, allowInvalid: true);
      if (tse == _signed) {
        expect(first, contains('TSE-Transaktion: 4711'));
        expect(first, contains(_signed['qr_code_data']! as String));
      } else {
        expect(first, contains(_de.tillTseFailed.substring(0, 6)));
        expect(first, isNot(contains('TSE-Transaktion')));
      }
      expect(jobs.last, _roll(tse), reason: 'the second print is the copy, byte-identical to its golden');
      _golden(name, jobs.last);
    });
  }
}
