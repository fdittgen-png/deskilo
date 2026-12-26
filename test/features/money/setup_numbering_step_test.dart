// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2875 — the numbering step of the setup guide. The invoice series' card
// arrives prefilled from the stored series and saves through the number
// sequences screen's own write; the preview is the number the next invoice
// will carry, formatted by the series' own formatter from the stored next
// value. Showing it, editing and saving take no number: the next value is
// unchanged after all of it. Save first names what the first invoice
// fixes, with the number it will carry; Cancel saves nothing. A change the
// series can no longer take (its date, once numbers were issued with it)
// says why and cannot be saved. One column on a phone. #4860 — the guide
// proposes the credit-note series too: until it is saved, credit notes take
// invoice numbers and the card says so; Save stores it.
import 'package:deskilo/app/routes/setup_grow_pages.dart';
import 'package:deskilo/core/ui/app_text_field.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(360, 2400);

const _stored = NumberSequence(
  journal: 'invoice',
  prefix: 'FA-',
  nextValue: 42,
  stored: true,
);

DemoMoney _money() =>
    DemoMoney()..numberSequences['invoice'] = _stored;

Future<void> _pump(WidgetTester tester, DemoMoney money) async {
  await pumpApp(
    tester,
    const SetupStepScreen(stepId: 'numbering', growPages: setupGrowPages),
    size: _phone,
    overrides: standardTestOverrides(
      money: money,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'numberSequences': true}),
    ),
  );
  await tester.pumpAndSettle();
}

String _next(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('setup-numbering-next')))
    .data!;

void main() {
  testWidgets('the next number is the series\' own format of the stored next '
      'value, and showing it takes none', (tester) async {
    final money = _money();
    await _pump(tester, money);
    expect(
      tester
          .widget<AppTextField>(
            find.byKey(const ValueKey('number-sequence-prefix-invoice')),
          )
          .controller
          .text,
      'FA-',
    );
    expect(_next(tester), _stored.format(42, kTestNow));
    expect(_next(tester), 'FA-${kTestNow.year}-0042');
    expect(money.numberSequences['invoice']!.nextValue, 42);
    expect(money.lastNumberSequence, isNull, reason: 'nothing written');
  });

  testWidgets('Save names what becomes permanent, Cancel stores nothing, and '
      'Save stores the new format; the preview follows, still at the same '
      'next value', (tester) async {
    final money = _money();
    await _pump(tester, money);
    await tester.enterText(
      find.byKey(const ValueKey('number-sequence-prefix-invoice')),
      'INV-',
    );
    await tester.pump();
    expect(_next(tester), 'FA-${kTestNow.year}-0042', reason: 'not saved yet');

    await tester.tap(
      find.byKey(const ValueKey('number-sequence-save-invoice')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lock-confirm-body'))).data,
      startsWith('The next invoice will be numbered INV-${kTestNow.year}-0042. '
          'Once an invoice takes a number from this series, that number is '
          'kept for good'),
    );
    await tester.tap(find.byKey(const ValueKey('lock-confirm-cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(money.lastNumberSequence, isNull, reason: 'cancel saves nothing');
    expect(money.numberSequences['invoice']!.prefix, 'FA-');

    await tester.tap(
      find.byKey(const ValueKey('number-sequence-save-invoice')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('lock-confirm-save')));
    await tester.pumpAndSettle();
    expect(money.numberSequences['invoice']!.prefix, 'INV-');
    expect(money.numberSequences['invoice']!.nextValue, 42);
    expect(_next(tester), 'INV-${kTestNow.year}-0042');
  });

  testWidgets('a date already printed on issued numbers cannot be removed: '
      'the reason shows and Save stays off', (tester) async {
    final money = _money();
    await _pump(tester, money);
    await tester.tap(find.byKey(const ValueKey('number-sequence-date-invoice')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Numbers were already issued with the date. Removing it could repeat '
        'one — change the prefix or suffix too.',
      ),
      findsOneWidget,
    );
    final save = find.byKey(const ValueKey('number-sequence-save-invoice'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(save, warnIfMissed: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('lock-confirm-body')), findsNothing);
    expect(money.lastNumberSequence, isNull, reason: 'nothing saved');
  });

  testWidgets('the guide proposes the credit-note series: unsaved it says '
      'credit notes take invoice numbers, and Save stores it', (tester) async {
    final money = _money();
    await _pump(tester, money);
    final card = find.byKey(const ValueKey('number-sequence-credit_note'));
    await tester.ensureVisible(card);
    expect(card, findsOneWidget);
    expect(
      find.byKey(const ValueKey('number-sequence-credit-note-unsaved')),
      findsOneWidget,
    );
    expect(money.numberSequences['credit_note']?.stored ?? false, isFalse);

    final save = find.byKey(const ValueKey('number-sequence-save-credit_note'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(money.numberSequences['credit_note']!.stored, isTrue);
    expect(
      find.byKey(const ValueKey('number-sequence-credit-note-unsaved')),
      findsNothing,
    );
  });

  testWidgets('one column on a phone', (tester) async {
    await _pump(tester, _money());
    expect(find.byKey(const ValueKey('setup-numbering-lock')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-step-one-column')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
