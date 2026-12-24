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
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/files/pdf_print.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/till_day.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:deskilo/features/money/presentation/counter_receipt_view.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/till_drawer/day_report_print.dart';
import 'package:deskilo/features/money/presentation/till_print_panel.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';

final _en = AppLocalizationsEn();
const _mmPt = 72 / 25.4;

/// The print dialog, faked: the PDFs it was handed, or a refusal.
class _Dialog {
  _Dialog({this.fails = false});

  final bool fails;
  final pages = <({Uint8List bytes, String name})>[];
  int asked = 0;

  Future<void> call(Uint8List bytes, {required String name}) async {
    asked++;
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

/// Taps [key], then lets the PDF be made (its fonts are read for real, its pages laid out under pump) until the
/// dialog was asked [n] times. The sale lives on the test's clock, so the tap stays there; each round yields to the
/// real event loop without waiting.
Future<void> _print(WidgetTester tester, Key key, _Dialog dialog, int n) async {
  await tester.tap(find.byKey(key));
  for (var i = 0; i < 4000 && dialog.asked < n; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  expect(
    dialog.asked,
    greaterThanOrEqualTo(n),
    reason: 'the PDF reached the dialog',
  );
  await _settle(tester);
}

List<Override> _web(
  DemoTill till,
  _Dialog dialog,
  DemoReceiptPrinter printer, {
  int paperMm = 58,
  bool web = true,
  List<Override> more = const [],
}) => [
  ...standardTestOverrides(),
  ...more,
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

/// The till's documents designed as [layout] by the business, the design
/// switched on.
List<Override> _designed(String layout) => [
  enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.invoicePdfTemplate}),
  invoicePdfTemplateProvider.overrideWith(
    (ref) async => InvoicePdfTemplate(layouts: {'till_receipt': layout, 'till_day_report': layout}),
  ),
];

/// The business is a test installation: every paper it prints says so.
final List<Override> _rehearsal = [
  currentWorkspaceProvider.overrideWith(
    (ref) async => const Workspace(
      // a business is a test installation until its environment says otherwise
      id: 'ws', name: 'Épicerie', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris',
      inviteCode: '', defaultLocale: 'en',
    ),
  ),
];

/// Reads the business, as the app's frame has done before any page of the till opens.
Future<void> _businessRead(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold))).read(currentWorkspaceProvider.future);

/// How often the PDF [bytes] carries the mark of a test installation.
int _marks(Uint8List bytes) =>
    _en.developmentWatermark.allMatches(pdfPageLines(bytes).join('\n')).length;

/// Opens the receipt view of the sale [receiptId] in [host].
Future<void> _openReceipt(WidgetTester tester, ValueNotifier<Widget> host, String receiptId) async {
  host.value = Builder(
    builder: (context) => TextButton(
      key: const ValueKey('open'),
      onPressed: () => showCounterReceiptSheet(context, workspaceId: 'ws', receiptId: receiptId),
      child: const Text('open'),
    ),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('open')));
  await _settle(tester);
  await tester.ensureVisible(find.byKey(const ValueKey('counter-receipt-print')));
}

void main() {
  group('a design of the till that is the business\'s own', () {
    setUp(designFallbacks.take);
    const size = Size(1024, 768);

    testWidgets('and is refused: the roll\'s default is printed and it is reported', (tester) async {
      final dialog = _Dialog();
      final host = await _pump(tester, size, _web(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20), dialog,
          DemoReceiptPrinter(), more: _designed('<report-layout><body><nosuch/></body></report-layout>')));
      host.value = const DayReportPrintButton(report: _day, currency: 'EUR');
      await _settle(tester);
      await _print(tester, const ValueKey('day-report-print'), dialog, 1);
      expect(_widthMm(dialog.pages.single.bytes), closeTo(58, 0.1), reason: 'the roll the setting names');
      expect(pdfPageLines(dialog.pages.single.bytes).join(), contains('Z-0007'));
      expect(find.text(_en.tillPrinted), findsOneWidget);
      expect(designFallbacks.take(), isTrue);
    });

    testWidgets('and is sound: it is printed and nothing is reported', (tester) async {
      final dialog = _Dialog();
      final host = await _pump(tester, size, _web(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20), dialog,
          DemoReceiptPrinter(),
          more: _designed('<report-layout page="Roll58"><body><text>Our own roll</text></body></report-layout>')));
      host.value = const DayReportPrintButton(report: _day, currency: 'EUR');
      await _settle(tester);
      await _print(tester, const ValueKey('day-report-print'), dialog, 1);
      expect(pdfPageLines(dialog.pages.single.bytes).join(), contains('Our own roll'));
      expect(designFallbacks.take(), isFalse);
    });

    testWidgets('and is refused like the default: it is said that nothing was printed', (tester) async {
      // no font, no document: neither design can be drawn
      // asked before the test's own source of assets, which stays in place for the tests after this one
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.allMessagesHandler = (channel, handler, message) => channel == 'flutter/assets'
          ? Future.value()
          : handler?.call(message) ?? messenger.delegate.send(channel, message);
      addTearDown(() => messenger.allMessagesHandler = null);
      final dialog = _Dialog();
      final host = await _pump(tester, size, _web(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20), dialog,
          DemoReceiptPrinter(), more: _designed('<report-layout><body><nosuch/></body></report-layout>')));
      host.value = const DayReportPrintButton(report: _day, currency: 'EUR');
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('day-report-print')));
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dialog.asked, 0);
      expect(find.text(_en.tillDayReportNotPrinted), findsOneWidget);
      expect(designFallbacks.take(), isFalse, reason: 'no other design was used');
    });
  });

  testWidgets('from a test installation the receipt, its copy and the day report say so on the paper; no other does', (
    tester,
  ) async {
    for (final (more, marks) in [(_rehearsal, 2), (const <Override>[], 0)]) {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
      final dialog = _Dialog();
      final host = await _pump(tester, const Size(1024, 768), _web(till, dialog, DemoReceiptPrinter(), more: more));
      await _businessRead(tester);
      final session = await _sale(tester, till, host);
      await _print(tester, const ValueKey('till-print'), dialog, 1);
      host.value = const DayReportPrintButton(report: _day, currency: 'EUR');
      await _settle(tester);
      await _print(tester, const ValueKey('day-report-print'), dialog, 2);
      await _openReceipt(tester, host, session.state.value.sold!.receiptId);
      await _print(tester, const ValueKey('counter-receipt-print'), dialog, 3);
      expect([for (final page in dialog.pages) _marks(page.bytes)], [marks, marks, marks]);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('from a test installation the day report on A4 says so', (tester) async {
    final saved = <Uint8List>[];
    final host = await _pump(tester, const Size(1024, 768), _web(
      DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20), _Dialog(), DemoReceiptPrinter(),
      more: [
        ..._rehearsal,
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({required Uint8List bytes, required String fileName}) async {
          saved.add(bytes);
          return SavedFile(fileName);
        }),
      ],
    ));
    await _businessRead(tester);
    host.value = const DayReportA4Button(report: _day, currency: 'EUR');
    await _settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('day-report-a4')));
      await untilReal(() => saved.isNotEmpty, what: 'the A4 day report');
    });
    await _settle(tester);
    expect(_marks(saved.single), greaterThanOrEqualTo(1));
  });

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
        await _print(tester, const ValueKey('till-print'), dialog, 1);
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
        await _print(tester, const ValueKey('till-print-copy'), dialog, 2);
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
        await _print(
          tester,
          const ValueKey('counter-receipt-print'),
          dialog,
          1,
        );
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
        await _print(tester, const ValueKey('day-report-print'), dialog, 1);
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
      await _print(tester, const ValueKey('till-print'), dialog, 1);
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
