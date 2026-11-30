// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4436 -- a sold line of traced goods names the track IDs it took on the till's receipt: as the sale is printed (from
// what the finalize answered) and as a copy is reprinted (from the frozen receipt), on the receipt printer's roll and in
// the receipt's document data. A page without the × sign prints a plain x, never a question mark; an untraced line
// prints as before.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/till_receipt.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

const _honey = ReceiptPrintLine(
  label: 'Honey',
  amount: '18.00',
  tracks: [
    LineTrack(kind: LineTrackKind.lot, code: 'LOT-7', quantity: '2'),
    LineTrack(kind: LineTrackKind.lot, code: 'LOT-9', quantity: '1'),
  ],
);

ReceiptPrint _print(List<ReceiptPrintLine> lines) => ReceiptPrint(
  business: 'Épicerie',
  title: 'Receipt R-00002',
  issuedAt: '2026-11-22',
  lines: lines,
  taxLabel: 'tax',
  tax: '0',
  totalLabel: 'Total',
  total: '18.00',
  tenders: const [],
);

String _roll(ReceiptPrint p, EscposCodePage page) => String.fromCharCodes(encodeReceipt(p, EscposProfile(codePage: page)));

/// A frozen line of a sale, as 0939 writes it with its `tracks`.
Map<String, Object?> _frozenLine(String label, {List<Map<String, Object?>> tracks = const []}) => {
  'kind': 'goods',
  'label': label,
  'quantity': 1,
  'vat_percent': 20,
  'commercial': {
    'version': 1,
    'quantity': '3',
    'unit': {'label': 'jar'},
    'amounts': {'currency': 'EUR', 'net_minor': '1500', 'tax_minor': '300', 'gross_minor': '1800'},
  },
  if (tracks.isNotEmpty) 'tracks': tracks,
};

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  group('the receipt printer', () {
    test('on the usual page the line is followed by its track IDs, with their quantities', () {
      final roll = _roll(_print([_honey]), EscposCodePage.cp858);
      expect(roll.indexOf('Honey'), lessThan(roll.indexOf('LOT-7')));
      expect(roll, contains('LOT-7 ${String.fromCharCode(0x80 + 0x1E)}2, LOT-9 ${String.fromCharCode(0x80 + 0x1E)}1'),
          reason: 'PC858 has the × sign, at 0x9E');
    });

    test('a page without the × sign prints a plain x, never a question mark', () {
      final roll = _roll(_print([_honey]), EscposCodePage.cp437);
      expect(roll, contains('LOT-7 x2, LOT-9 x1'));
      expect(roll, isNot(contains('LOT-7 ?')));
    });

    test('an untraced line prints no track line', () {
      const milk = ReceiptPrintLine(label: 'Oat milk', amount: '2.10');
      expect(encodeReceipt(_print([milk]), const EscposProfile()), encodeReceipt(_print([milk]), const EscposProfile()));
      expect(_roll(_print([milk]), EscposCodePage.cp858), isNot(contains('LOT')));
    });
  });

  test('a sale as printed names what each goods line took, from the finalize\'s answer', () {
    const sold = TillSold(
      receiptId: 'r-1',
      number: 'R-00002',
      totals: TillTotals(netMinor: 1500, taxMinor: 300, grossMinor: 1800, currency: 'EUR'),
      lines: [
        TillSoldLine(lineNo: 1, tracks: [
          TillTrack(kind: 'lot', code: 'LOT-7', quantity: '2'),
          TillTrack(kind: 'lot', code: 'LOT-9', quantity: '1'),
          TillTrack(kind: 'mystery', code: 'X'),
          TillTrack(kind: 'lot', code: ''),
        ]),
      ],
    );
    const draft = TillDraft(
      receiptId: 'r-1',
      revision: 1,
      totals: TillTotals(netMinor: 1500, taxMinor: 300, grossMinor: 1800, currency: 'EUR'),
      lines: [TillPricedLine(label: 'Honey', grossMinor: 1800, quantity: '3'), TillPricedLine(label: 'Bag', grossMinor: 0, quantity: '1')],
      issueReceipt: 'supported',
    );
    final receipt = tillReceiptOf(
      l10n: _en,
      fmt: _format,
      sale: (
        business: 'Épicerie',
        sold: sold,
        draft: draft,
        lines: const [
          TillLine(itemId: 'honey', name: 'Honey', quantity: '3', unit: 'jar'),
          TillLine(itemId: 'bag', name: 'Bag', quantity: '1', unit: ''),
        ],
        at: DateTime(2026, 11, 22, 10),
        givenMinor: 1800,
        changeMinor: 0,
      ),
      copy: null,
    );
    expect(receipt.lines[0].tracks.map((t) => t.text), ['LOT-7 ×2', 'LOT-9 ×1'], reason: 'what cannot be read is left out');
    expect(receipt.lines[1].tracks, isEmpty);
    expect((tillReportData(receipt)['lines']! as List).first, containsPair('track_ids', 'LOT-7 ×2, LOT-9 ×1'));
  });

  test('a copy reprinted from the frozen receipt names the same track IDs; a line without them names none', () {
    final doc = CounterReceiptDocument.decode({
      'version': 1,
      'number': 'R-00002',
      'currency': 'EUR',
      'price_basis': 'gross',
      'issued_at': '2026-11-22T10:00:00Z',
      'tax_point': '2026-11-22',
      'lines': [
        _frozenLine('Honey', tracks: [
          {'kind': 'lot', 'code': 'LOT-7', 'quantity': '2'},
          {'kind': 'piece', 'code': 'TAG-0042'},
        ]),
        _frozenLine('Oat milk'),
      ],
      'totals': {'net_minor': '3000', 'tax_minor': '600', 'gross_minor': '3600', 'currency': 'EUR'},
      'tax_breakdown': const <Object?>[],
      'source': {'kind': 'counter', 'ref': ''},
      'financial_subject_id': null,
      'operation': {'country': 'FR', 'operation': 'issue_receipt', 'regime': 'none', 'adapter': 'counter_receipt_v1'},
    });
    expect(doc.lines[0].tracks.map((t) => t.text), ['LOT-7 ×2', 'TAG-0042']);
    expect(doc.lines[1].tracks, isEmpty);
    final copy = counterReceiptPrint(_en, _format, doc, business: 'Épicerie', copy: 1);
    expect(copy.lines[0].tracks, doc.lines[0].tracks);
    expect(copy.lines[1].tracks, isEmpty);
  });
}
