// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The acts of whoever manages the pay: add and correct terms, end the employment, state the account; what a lost answer,
// a change in the meantime and a refusal do to an open form. The buttons of the section open showEmploymentTermSheet,
// showEmploymentEndSheet and showEmployeeAccountSheet.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/domain/employment.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/members/presentation/widgets/employment_section.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ux/experience_guards.dart' show loadRealFonts;
import 'employment_kit.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _input(String key) => find.descendant(of: _key(key), matching: find.byType(EditableText));

/// Opens the section for whoever manages the pay, and the form behind [act].
Future<void> _open(WidgetTester t, CountingEmployment kept, String act, {Size size = const Size(390, 844)}) async {
  await pumpEmployment(
    t,
    kept,
    scrolling(EmploymentSection(workspaceId: space, memberId: person, nameOf: (id) => 'Writer')),
    held: const {WorkspacePermission.managePay},
    size: size,
  );
  await t.ensureVisible(_key(act));
  await t.tap(_key(act));
  await settle(t);
}

/// Types [text] into the field [key].
Future<void> _type(WidgetTester t, String key, String text) async {
  await t.ensureVisible(_input(key));
  await t.enterText(_input(key), text);
  await settle(t);
}

/// Presses [button].
Future<void> _press(WidgetTester t, String button) async {
  await t.ensureVisible(_key(button));
  await t.tap(_key(button));
  await settle(t);
}

Future<Employment> _now(CountingEmployment kept) => kept.store.of(space, person);

void main() {
  late CountingEmployment kept;
  setUp(() => kept = CountingEmployment((_) => EmploymentReach.whole));

  testWidgets('new terms say beforehand that the open ones end the day before', (t) async {
    await kept.store.saveTerm(
      space,
      const EmploymentChange(memberId: person, follows: 0, requestId: 'seed'),
      validFrom: DateTime(2025, 6),
      pay: const EmploymentPay(monthlyAmountMinor: 240000, currencyCode: 'EUR'),
    );
    await _open(t, kept, 'employment-add');
    expect(_key('employment-ends-open'), findsNothing);
    await _type(t, 'employment-first', '3/1/2027');
    expect(t.widget<Text>(_key('employment-ends-open')).data, contains('28'));
    await _type(t, 'employment-amount', '2600');
    await _press(t, 'employment-term-save');
    final terms = (await _now(kept)).terms!;
    expect(terms.first.validUntil, DateTime(2027, 3));
    expect(terms.last.pay.monthlyAmountMinor, 260000);
    expect(_key('employment-term-save'), findsNothing);
    expect(t.widget<Text>(_key('employment-next')).data, contains('600'));
  });

  for (final (size, paired) in const [(Size(390, 844), false), (Size(1440, 900), true)]) {
    testWidgets('at ${size.width.round()} the two days and the amount with its currency ${paired ? 'share a line' : 'stand in one column'}', (t) async {
      await loadRealFonts();
      await _open(t, kept, 'employment-add', size: size);
      double top(String key) => t.getTopLeft(_key(key)).dy;
      expect(top('employment-first') == top('employment-last'), paired);
      expect(top('employment-amount') == top('employment-currency'), paired);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('with the keyboard open the form is still saved, and an empty amount is no zero', (t) async {
    await _open(t, kept, 'employment-add');
    t.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(t.view.resetViewInsets);
    await settle(t);
    await _type(t, 'employment-first', '1/4/2027');
    await _press(t, 'employment-term-save');
    expect(t.takeException(), isNull);
    expect((await _now(kept)).terms!.single.pay.monthlyAmountMinor, isNull);
  });

  testWidgets('a lost answer is sent again under the same request and written once', (t) async {
    await _open(t, kept, 'employment-add');
    await _type(t, 'employment-first', '1/4/2027');
    kept.loseNext = true;
    await _press(t, 'employment-term-save');
    expect(find.textContaining('No answer came'), findsOneWidget);
    await _press(t, 'employment-term-save');
    expect(kept.sent, hasLength(2));
    expect(kept.sent.toSet(), hasLength(1));
    expect((await _now(kept)).history, hasLength(1));
  });

  testWidgets('a change in the meantime is said, read again, and what was typed stays and is saved after it', (t) async {
    await seedTerms(kept);
    await _open(t, kept, 'employment-correct-term-1');
    await _type(t, 'employment-amount', '2500');
    await kept.store.saveTerm(
      space,
      const EmploymentChange(memberId: person, follows: 3, requestId: 'other'),
      termId: 'term-2',
      validFrom: DateTime(2027, 2),
      pay: const EmploymentPay(monthlyAmountMinor: 270000, currencyCode: 'EUR'),
    );
    await _press(t, 'employment-term-save');
    expect(find.textContaining('Somebody changed this in the meantime'), findsOneWidget);
    expect(t.widget<EditableText>(_input('employment-amount')).controller.text, '2500');
    await _press(t, 'employment-term-save');
    expect(kept.sent.toSet(), hasLength(2));
    final terms = (await _now(kept)).terms!;
    expect([for (final term in terms) term.pay.monthlyAmountMinor], [250000, 270000]);
  });

  testWidgets('ending says what is taken back, and then does it', (t) async {
    await seedTerms(kept);
    await _open(t, kept, 'employment-end');
    await _press(t, 'employment-end-save');
    expect(find.text('State the day'), findsOneWidget);
    await _type(t, 'employment-end-last', '12/31/2026');
    expect(t.widget<Text>(_key('employment-end-takes-back-term-2')).data, contains('600'));
    await _press(t, 'employment-end-save');
    final terms = (await _now(kept)).terms!;
    expect(terms.single.validUntil, DateTime(2027));
    expect(t.widget<Text>(_key('employment-next')).data, contains('31'));
  });

  testWidgets('the account is stated, marked when the check fails, and taken away by its own switch', (t) async {
    await _open(t, kept, 'employment-account-edit');
    await _press(t, 'employment-account-save');
    expect(find.text('State the IBAN'), findsOneWidget);
    await _type(t, 'employment-iban', 'XY123');
    await _press(t, 'employment-account-save');
    expect(_key('employment-account-unchecked'), findsOneWidget);
    await _press(t, 'employment-account-edit');
    await _press(t, 'employment-no-account');
    await _press(t, 'employment-account-save');
    expect(find.text('Bank account missing'), findsOneWidget);
    expect((await _now(kept)).accountRevision, 2);
  });

  testWidgets('a currency half typed breaks nothing and is not sent', (t) async {
    await _open(t, kept, 'employment-add');
    await _type(t, 'employment-first', '1/4/2027');
    await _type(t, 'employment-amount', '2500');
    await t.enterText(_key('employment-currency'), 'C');
    await settle(t);
    await _press(t, 'employment-term-save');
    expect(t.takeException(), isNull);
    expect(kept.sent, isEmpty);
    await t.enterText(_key('employment-currency'), 'CHF');
    await settle(t);
    await _press(t, 'employment-term-save');
    expect((await _now(kept)).terms!.single.pay.currencyCode, 'CHF');
  });

  for (final (code, detail, words) in [
    (DkCode.dko01, 'employment_overlap', 'overlap other terms'),
    (DkCode.dko01, 'employment_nothing_to_end', 'last beyond that day'),
    (DkCode.dko01, 'account_erased', 'erased their membership'),
    (DkCode.dkn01, 'x', 'closed to you'),
    (DkCode.dko01, 'something_new', 'That was not saved.'),
  ]) {
    testWidgets('the refusal $detail reads "$words" and keeps the form', (t) async {
      await _open(t, kept, 'employment-add');
      await _type(t, 'employment-first', '1/4/2027');
      kept.refuseNext = (code, detail);
      await _press(t, 'employment-term-save');
      expect(find.textContaining(words), findsOneWidget);
      expect(_key('employment-term-save'), findsOneWidget);
    });
  }
}
