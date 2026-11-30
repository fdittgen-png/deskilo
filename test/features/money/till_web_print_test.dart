// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the till's documents in a browser, through the print dialog (faked: it keeps the PDF it was handed): after a
// sale, Print hands the receipt over as a page as wide as the roll the setting names, with no printer named and no
// drawer kicked; a second print is a copy the server counted; a receipt opened later prints a counted copy in place of
// the note; the day report prints too; a document that does not reach the dialog says so and the sale stays made. In
// an app nothing of this is offered. At 1024 and 1440.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_receipt_printer_overrides.dart';
import 'package:deskilo/core/files/pdf_print.dart';
import 'package:deskilo/features/money/domain/till_day.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:deskilo/features/money/presentation/counter_receipt_view.dart';
import 'package:deskilo/features/money/presentation/till_drawer/day_report_print.dart';
import 'package:deskilo/features/money/presentation/till_print_panel.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _mmPt = 72 / 25.4;

/// The print dialog, faked: the PDFs it was handed, or a refusal.
class _Dialog {
  _Dialog({this.fails = false});

  final bool fails;
  final pages = <({Uint8List bytes, String name})>[];

  Future<void> call(Uint8List bytes, {required String name}) async {
    if (fails) throw StateError('no dialog');
    pages.add((bytes: bytes, name: name));
  }
}

/// The width of the PDF's single page, in millimetres.
double _widthMm(Uint8List bytes) {
  final boxes = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]')
      .allMatches(latin1.decode(bytes))
      .toList();
  expect(boxes, hasLength(1), reason: 'one page, as long as the receipt');
  return double.parse(boxes.single.group(1)!) / _mmPt;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Lets the PDF be made (fonts read, pages laid out) until the dialog holds [n] pages.
Future<void> _printed(WidgetTester tester, _Dialog dialog, int n) async {
  for (var i = 0; i < 80 && dialog.pages.length < n; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await _settle(tester);
}

List<Override> _web(
  DemoTill till,
  _Dialog dialog,
  DemoReceiptPrinter printer, {
  int paperMm = 58,
  bool web = true,
}) => [
  ...standardTestOverrides(),
  tillPortProvider.overrideWithValue(till),
  tillPrinterOnProvider.overrideWithValue(true),
  // a browser names no printer: only the roll's width is set
  tillPrinterStoreProvider.overrideWithValue(
    DemoTillPrinterStore(TillPrinterSettings(paperMm: paperMm, drawer: true)),
  ),
  receiptSenderProvider.overrideWith((ref, s) => printer),
  tillBusinessProvider.overrideWithValue((id: 'ws', name: 'Épicerie')),
  pdfPrintAvailableProvider.overrideWithValue(web),
  pdfPrinterProvider.overrideWithValue(dialog.call),
  counterDocumentChannelProvider.overrideWith((ref, _) => 'print'),
];

Future<TillSession> _sale(
  WidgetTester tester,
  DemoTill till,
  ValueNotifier<Widget> host,
) async {
  final session = TillSession(port: till, workspaceId: 'ws');
  unawaited(session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
  await _settle(tester);
  unawaited(session.payCash(500));
  await _settle(tester);
  final s = session.state.value;
  host.value = TillPrintPanel(
    sold: s.sold!,
    draft: s.draft!,
    lines: s.lines,
    changeMinor: s.change ?? 0,
    cash: s.soldCash,
  );
  await _settle(tester);
  return session;
}

Future<ValueNotifier<Widget>> _pump(
  WidgetTester tester,
  Size size,
  List<Override> overrides,
) async {
  final host = ValueNotifier<Widget>(const SizedBox());
  await pumpApp(
    tester,
    Scaffold(
      body: ValueListenableBuilder<Widget>(
        valueListenable: host,
        builder: (_, w, _) => w,
      ),
    ),
    size: size,
    overrides: overrides,
  );
  return host;
}

const _day = DayReport(
  dayCloseId: 'z-1',
  number: 'Z-0007',
  businessDate: '2026-11-22',
  sessions: [],
  differencesMinor: 0,
  salesByRate: [],
  salesByTender: {'cash': 4200},
  salesTotalMinor: 4200,
  firstReceipt: 'R-00001',
  lastReceipt: 'R-00009',
  correctionsMinor: 0,
  refunds: {},
  paidInMinor: 0,
  paidOutMinor: 0,
);

void main() {
  for (final size in const [Size(1024, 768), Size(1440, 900)]) {
    final at = '${size.width.toInt()}';

    testWidgets(
      'after a sale Print hands the receipt to the dialog on the 58 mm roll; a second print is a counted copy ($at)',
      (tester) async {
        final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
        final dialog = _Dialog();
        final printer = DemoReceiptPrinter();
        final host = await _pump(tester, size, _web(till, dialog, printer));
        final session = await _sale(tester, till, host);
        expect(
          dialog.pages,
          isEmpty,
          reason: 'a browser prints nothing by itself',
        );
        await tester.tap(find.byKey(const ValueKey('till-print')));
        await _printed(tester, dialog, 1);
        expect(dialog.pages, hasLength(1));
        expect(
          _widthMm(dialog.pages.single.bytes),
          closeTo(58, 0.1),
          reason: 'the roll the setting names',
        );
        expect(
          dialog.pages.single.name,
          _en.tillReceiptNumber(session.state.value.sold!.number),
        );
        expect(find.text(_en.tillPrinted), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('till-print-copy')));
        await _printed(tester, dialog, 2);
        expect(dialog.pages, hasLength(2));
        expect(
          await till.copy(
            'ws',
            requestId: 'next',
            receiptId: session.state.value.sold!.receiptId,
          ),
          2,
          reason: 'the second print was the first copy the server counted',
        );
        expect(
          printer.jobs,
          isEmpty,
          reason: 'no receipt printer and no drawer in a browser',
        );
      },
    );

    testWidgets(
      'a receipt opened later prints a counted copy in place of the note, on the 80 mm roll ($at)',
      (tester) async {
        final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
        final dialog = _Dialog();
        final host = await _pump(
          tester,
          size,
          _web(till, dialog, DemoReceiptPrinter(), paperMm: 80),
        );
        final session = await _sale(tester, till, host);
        final sold = session.state.value.sold!;
        host.value = Builder(
          builder: (context) => TextButton(
            key: const ValueKey('open'),
            onPressed: () => showCounterReceiptSheet(
              context,
              workspaceId: 'ws',
              receiptId: sold.receiptId,
            ),
            child: const Text('open'),
          ),
        );
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('open')));
        await _settle(tester);
        expect(
          find.byKey(const ValueKey('counter-receipt-print-note')),
          findsNothing,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('counter-receipt-print')),
        );
        await tester.tap(find.byKey(const ValueKey('counter-receipt-print')));
        await _printed(tester, dialog, 1);
        expect(dialog.pages, hasLength(1));
        expect(_widthMm(dialog.pages.single.bytes), closeTo(80, 0.1));
        expect(
          await till.copy('ws', requestId: 'next', receiptId: sold.receiptId),
          2,
          reason: 'the print was copy 1, counted',
        );
      },
    );

    testWidgets(
      'the day report prints through the dialog with no printer named ($at)',
      (tester) async {
        final dialog = _Dialog();
        final host = await _pump(
          tester,
          size,
          _web(
            DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20),
            dialog,
            DemoReceiptPrinter(),
          ),
        );
        host.value = const DayReportPrintButton(report: _day, currency: 'EUR');
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('day-report-print')));
        await _printed(tester, dialog, 1);
        expect(dialog.pages, hasLength(1));
        expect(_widthMm(dialog.pages.single.bytes), closeTo(58, 0.1));
        expect(find.text(_en.tillPrinted), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a receipt that does not reach the dialog says so, and the sale stays made',
    (tester) async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
      final dialog = _Dialog(fails: true);
      final host = await _pump(
        tester,
        const Size(1024, 768),
        _web(till, dialog, DemoReceiptPrinter()),
      );
      final session = await _sale(tester, till, host);
      await tester.tap(find.byKey(const ValueKey('till-print')));
      for (
        var i = 0;
        i < 40 && find.text(_en.tillNotPrinted).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(find.text(_en.tillNotPrinted), findsOneWidget);
      expect(session.state.value.sold, isNotNull);
    },
  );

  testWidgets(
    'in an app the receipt view keeps its note and offers no dialog',
    (tester) async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
      final host = await _pump(
        tester,
        const Size(1024, 768),
        _web(till, _Dialog(), DemoReceiptPrinter(), web: false),
      );
      final session = await _sale(tester, till, host);
      final sold = session.state.value.sold!;
      host.value = Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showCounterReceiptSheet(
            context,
            workspaceId: 'ws',
            receiptId: sold.receiptId,
          ),
          child: const Text('open'),
        ),
      );
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('open')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('counter-receipt-print')), findsNothing);
      expect(
        find.byKey(const ValueKey('counter-receipt-print-note')),
        findsOneWidget,
      );
    },
  );
}
