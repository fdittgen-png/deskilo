// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4859 -- one series card says one thing: a credit-note series not saved yet numbers nothing, so its preview is the
// number it starts at once saved, beside the note that credit notes take invoice numbers until then; a saved one is
// the next number. "Gapless — guaranteed" states the series, never a box to tick: no checked or selected state.
// #5209 -- an invoice series whose number passes 21 letters and digits says, under its preview, that its invoices
// would carry no payment reference; the default series says nothing.
import 'package:deskilo/features/money/presentation/screens/number_sequences_screen.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<void> _pumpCard(WidgetTester tester, NumberSequence sequence) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        money: DemoMoney(),
      ),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: NumberSequenceCard(sequence: sequence)),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _preview(WidgetTester tester, String journal) =>
    tester.widget<Text>(find.byKey(ValueKey('number-sequence-preview-$journal'))).data!;

void main() {
  testWidgets('#4859 an unsaved credit-note series previews the number it starts at once saved', (tester) async {
    await _pumpCard(tester, NumberSequence.defaultsFor('credit_note'));
    expect(_preview(tester, 'credit_note'), startsWith('Next number once saved · CN-'));
    expect(find.byKey(const ValueKey('number-sequence-credit-note-unsaved')), findsOneWidget);
  });

  testWidgets('#4859 a saved credit-note series previews its next number, with no caveat', (tester) async {
    await _pumpCard(tester, NumberSequence.defaultsFor('credit_note').copyWith(stored: true, nextValue: 3));
    expect(_preview(tester, 'credit_note'), matches(RegExp(r'^Next number · CN-\d{4}-0003$')));
    expect(find.byKey(const ValueKey('number-sequence-credit-note-unsaved')), findsNothing);
  });

  testWidgets('#4859 "Gapless — guaranteed" is a statement, never an unticked box', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpCard(tester, NumberSequence.defaultsFor('invoice'));
    final label = find.byKey(const ValueKey('number-sequence-gapless-invoice'));
    expect(label, findsOneWidget);
    expect(find.byType(Chip), findsNothing);
    final node = tester.getSemantics(find.text('Gapless — guaranteed'));
    expect(node, isNot(isSemantics(hasCheckedState: true)));
    expect(node, isNot(isSemantics(hasSelectedState: true)));
    semantics.dispose();
  });

  testWidgets('#5209 a prefix and suffix that leave no room for a payment reference are said', (tester) async {
    await _pumpCard(tester, NumberSequence.defaultsFor('invoice'));
    expect(find.byKey(const ValueKey('number-sequence-no-reference')), findsNothing,
        reason: 'INV-2026-0001 leaves room');
    await tester.enterText(find.byKey(const ValueKey('number-sequence-prefix-invoice')), 'ATELIERNORD-');
    await tester.enterText(find.byKey(const ValueKey('number-sequence-suffix-invoice')), '-LYON');
    await tester.pump();
    expect(find.byKey(const ValueKey('number-sequence-no-reference')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('number-sequence-suffix-invoice')), '');
    await tester.pump();
    expect(find.byKey(const ValueKey('number-sequence-no-reference')), findsNothing,
        reason: 'shortened, the reference fits again');
  });

  testWidgets('a series that has used nine tenths of its digits says from which number on they are longer', (tester) async {
    const hint = ValueKey('number-sequence-longer-invoice');
    NumberSequence at(int next) => NumberSequence.defaultsFor('invoice').copyWith(stored: true, nextValue: next);
    for (final (next, said) in [(9000, false), (9001, true), (9999, true), (10000, false)]) {
      await tester.pumpWidget(const SizedBox());
      await _pumpCard(tester, at(next));
      expect(find.byKey(hint), said ? findsOneWidget : findsNothing, reason: 'next is $next');
    }
    await tester.pumpWidget(const SizedBox());
    await _pumpCard(tester, at(9999));
    expect(find.text('From 10000 on, numbers are one digit longer.'), findsOneWidget);
    expect(at(10000).format(10000, DateTime(2026)), 'INV-2026-10000');
  });
}
