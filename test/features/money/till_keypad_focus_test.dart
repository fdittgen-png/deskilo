// SPDX-License-Identifier: AGPL-3.0-or-later
// #4448 -- the numeric keypad types into the field in focus: a barcode into the scan field (digits only, no decimal mark), and, in a
// window that opens over the till, a weight, a price or the cash handed over, through the pad that window takes where the till has a
// keypad. A till without one shows no pad.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_keypad.dart';
import 'package:deskilo/features/money/presentation/till_basket.dart';
import 'package:deskilo/features/money/presentation/till_keypad_pad.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_tools.dart';
import 'package:deskilo/features/money/presentation/till_scan.dart';
import 'package:deskilo/features/money/presentation/till_weigh_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

String _text(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField))).controller!.text;

void main() {
  testWidgets('the keypad of the layout types a barcode into the scan field while it has the focus, digits only', (tester) async {
    final typed = ValueNotifier(const TillKeypadEntry());
    addTearDown(typed.dispose);
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: Column(
            children: [
              TillScanField(onScan: (_) async {}),
              SizedBox(height: 300, child: TillKeypadTool(typed: typed, separator: ',', target: ref.watch(tillKeypadTargetProvider))),
            ],
          ),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.pump();
    for (final k in ['4', '0', '0', '6']) {
      await tester.tap(find.byKey(ValueKey('till-keypad-$k')));
      await tester.pump();
    }
    expect(_text(tester, 'till-scan'), '4006', reason: 'typed into the field in focus');
    expect(typed.value.isEmpty, isTrue, reason: 'and not into the quantity of the next key');
    expect(find.byKey(const ValueKey('till-keypad-,')), findsNothing, reason: 'a barcode has no decimal mark');
    await tester.tap(find.byKey(const ValueKey('till-keypad-back')));
    await tester.pump();
    expect(_text(tester, 'till-scan'), '400');
  });

  testWidgets('a weight asked over the till takes the pad of the keypad, typed with the reader\'s decimal mark', (tester) async {
    String? answer;
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => TextButton(
          key: const ValueKey('open'),
          onPressed: () async {
            ref.read(tillKeypadSeparatorProvider).value = ',';
            answer = (await showTillWeighDialog(context, current: const TillLine(itemId: 'i', name: 'Beans', quantity: '', unit: 'kg')))?.typed;
          },
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    for (final k in ['1', ',', '5']) {
      await tester.tap(find.byKey(ValueKey('till-pad-$k')));
      await tester.pump();
    }
    expect(_text(tester, 'till-quantity'), '1,5');
    await tester.tap(find.byKey(const ValueKey('till-quantity-confirm')));
    await tester.pumpAndSettle();
    expect(answer, '1,5');
  });

  testWidgets('a till without a keypad shows no pad in the window', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showTillQuantityDialog(context, current: const TillLine(itemId: 'i', name: 'Beans', quantity: '', unit: 'kg')),
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('till-quantity')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-pad-1')), findsNothing);
  });
}
