// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 -- the receipt of the sale just made, on the till's printer: with the business printing its receipts, a cash
// sale opens the drawer the printer drives; Print sends the receipt and a second print is the copy the server counted
// (COPY 1), never a new receipt; a printer that cannot be reached says so in words and the sale stays made; a card sale
// opens no drawer; with the business printing nothing, the till shows no printing at all. At 1024 and 1440. #4366: a
// till set to print the receipt prints it by itself whatever the device's setting, and one set to nothing never does.
// #4373 -- a sale recorded offline prints a receipt that says so, with its number on the till and its tax by rate, and a
// second print is a copy the device counts (no receipt number to count it against on the server yet).
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_receipt_printer_overrides.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart' show drawerKick;
import 'package:deskilo/features/money/domain/till_drawer.dart' show TillDrawerTransport, TillReceiptOffer;
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_print_job.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:deskilo/features/money/presentation/till_print_panel.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _settings = TillPrinterSettings(host: 'printer.local', drawer: true);
final _kick = tillPrintJob(settings: _settings, kickDrawer: true);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<(DemoReceiptPrinter, TillSession)> _sold(WidgetTester tester, {required Size size, bool on = true, bool reachable = true, bool card = false, TillReceiptOffer? offer, TillDrawerTransport? drawer, TillPrintMode mode = TillPrintMode.ask, OfflineSale? offline}) async {
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
  final session = TillSession(port: till, workspaceId: 'ws');
  final printer = DemoReceiptPrinter(reachable: reachable);
  final panel = ValueNotifier<Widget>(const SizedBox());
  await pumpApp(
    tester,
    Scaffold(body: ValueListenableBuilder<Widget>(valueListenable: panel, builder: (_, w, _) => w)),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      tillPortProvider.overrideWithValue(till),
      tillPrinterOnProvider.overrideWithValue(on),
      tillPrinterStoreProvider.overrideWithValue(DemoTillPrinterStore(_settings.copyWith(mode: mode))),
      receiptSenderProvider.overrideWith((ref, s) => printer),
      tillBusinessProvider.overrideWithValue((id: 'ws', name: 'Épicerie')),
    ],
  );
  unawaited(session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
  await _settle(tester);
  unawaited(card ? session.payCard() : session.payCash(500));
  await _settle(tester);
  if (card) {
    // the terminal accepts the card: the sale is made
    unawaited(session.cardAnswer('accepted'));
    await _settle(tester);
  }
  final s = session.state.value;
  panel.value = offline != null
      ? TillPrintPanel.offline(sold: s.sold!, offline: offline, offer: offer, drawer: drawer)
      : TillPrintPanel(sold: s.sold!, draft: s.draft!, lines: s.lines, changeMinor: s.change ?? 0, cash: s.soldCash, offer: offer, drawer: drawer);
  await _settle(tester);
  return (printer, session);
}

/// Whether [job] carries the drawer-kick command anywhere.
bool _holdsKick(List<int> job) {
  final kick = drawerKick();
  for (var i = 0; i + kick.length <= job.length; i++) {
    var all = true;
    for (var j = 0; j < kick.length && all; j++) {
      all = job[i + j] == kick[j];
    }
    if (all) return true;
  }
  return false;
}

void main() {
  for (final size in const [Size(1024, 768), Size(1440, 900)]) {
    testWidgets('a cash sale opens the drawer; Print sends the receipt and a second print is COPY 1 (${size.width.toInt()})', (tester) async {
      final (printer, _) = await _sold(tester, size: size);
      expect(printer.jobs, [_kick], reason: 'the drawer opens for the cash, once');
      await tester.tap(find.byKey(const ValueKey('till-print')));
      await _settle(tester);
      expect(find.text(_en.tillPrinted), findsOneWidget);
      expect(String.fromCharCodes(printer.jobs.last), isNot(contains('COPY')));
      await tester.tap(find.byKey(const ValueKey('till-print-copy')));
      await _settle(tester);
      expect(String.fromCharCodes(printer.jobs.last), contains('COPY 1'), reason: 'the copy the server counted');
      expect(printer.jobs.where((j) => j.length == _kick.length && j.toString() == _kick.toString()), hasLength(1), reason: 'the drawer opens once');
    });
  }

  testWidgets('a sale recorded offline prints as one, with its number on the till and its tax, and a reprint is COPY 1', (tester) async {
    final offline = OfflineSale(
      seq: 3,
      requestId: 'req-3',
      occurredAt: DateTime.utc(2026, 11, 28, 10),
      lines: const [OfflineLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unitMinor: 211, vatPercent: '5.5')],
      cashGivenMinor: 500,
      changeMinor: 289,
    );
    final (printer, _) = await _sold(tester, size: const Size(1024, 768), offline: offline);
    await tester.tap(find.byKey(const ValueKey('till-print')));
    await _settle(tester);
    final first = String.fromCharCodes(printer.jobs.last);
    expect(first, contains('Recorded offline'));
    expect(first, contains('sale 3 of this till'));
    expect(first, isNot(contains('R-0')), reason: 'no receipt number before the server gives one');
    expect(first, contains('of which tax at 5.5'));
    expect(first, contains('Not signed'));
    await tester.tap(find.byKey(const ValueKey('till-print-copy')));
    await _settle(tester);
    expect(String.fromCharCodes(printer.jobs.last), contains('COPY 1'), reason: 'counted on the device');
  });

  testWidgets('a printer that cannot be reached says so, and the sale stays made', (tester) async {
    final (_, session) = await _sold(tester, size: const Size(1024, 768), reachable: false);
    await tester.tap(find.byKey(const ValueKey('till-print')));
    await _settle(tester);
    expect(find.text(_en.tillNotPrinted), findsOneWidget);
    expect(find.byKey(const ValueKey('till-print-again')), findsOneWidget);
    expect(session.state.value.sold, isNotNull);
  });

  testWidgets('a card sale opens no drawer', (tester) async {
    final (printer, session) = await _sold(tester, size: const Size(1024, 768), card: true);
    expect(session.state.value.sold, isNotNull);
    expect(session.state.value.soldCash, isFalse);
    expect(printer.jobs, isEmpty);
  });

  testWidgets('with the business printing nothing, the till shows no printing', (tester) async {
    final (printer, _) = await _sold(tester, size: const Size(1024, 768), on: false);
    expect(find.byKey(const ValueKey('till-print')), findsNothing);
    expect(find.byKey(const ValueKey('till-printer-setup')), findsNothing);
    expect(printer.jobs, isEmpty);
  });

  testWidgets('a till set to print the receipt prints it by itself, though the device only asks', (tester) async {
    final (printer, _) = await _sold(tester, size: const Size(1024, 768), offer: TillReceiptOffer.print);
    expect(printer.jobs, hasLength(1), reason: 'the receipt, once');
    expect(printer.jobs.single.toString(), isNot(_kick.toString()));
    expect(find.text(_en.tillPrinted), findsOneWidget);
  });

  testWidgets('a till set to nothing by itself prints nothing, though the device prints every sale', (tester) async {
    final (printer, _) = await _sold(tester, size: const Size(1024, 768), offer: TillReceiptOffer.none, mode: TillPrintMode.always);
    expect(printer.jobs, [_kick], reason: 'only the drawer opens for the cash');
    expect(find.byKey(const ValueKey('till-print')), findsOneWidget, reason: 'the cashier can still print it');
  });

  // #4368 -- the till names what opens its drawer: only the printer, or nothing named, lets this device's printer kick it
  for (final drawer in const [TillDrawerTransport.none, TillDrawerTransport.terminal]) {
    testWidgets('a till whose drawer opens from ${drawer.name} is not kicked by the printer after a cash sale', (tester) async {
      final (printer, _) = await _sold(tester, size: const Size(1024, 768), drawer: drawer);
      expect(printer.jobs, isEmpty, reason: 'no printer opens a drawer the till gives to $drawer');
      await tester.tap(find.byKey(const ValueKey('till-print')));
      await _settle(tester);
      expect(printer.jobs, hasLength(1));
      expect(_holdsKick(printer.jobs.single), isFalse, reason: 'the receipt prints without the kick');
    });
  }

  testWidgets('a till whose drawer opens from its printer is kicked after a cash sale', (tester) async {
    final (printer, _) = await _sold(tester, size: const Size(1024, 768), drawer: TillDrawerTransport.printer);
    expect(printer.jobs, [_kick]);
  });
}
