// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment in a member's record: what each reader sees of it, and that nobody else asks for it.
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/members/presentation/widgets/employment_section.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'employment_kit.dart';

final _section = EmploymentSection(workspaceId: space, memberId: person, nameOf: (id) => 'Writer');
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  for (final (size, scale, locale) in [
    (const Size(390, 844), 1.0, const Locale('en')),
    (const Size(390, 844), 2.0, const Locale('en')),
    (const Size(1024, 900), 1.0, const Locale('de')),
    (const Size(1440, 1000), 1.0, const Locale('en')),
  ]) {
    testWidgets('whoever manages the pay reads it all at ${size.width}, text x$scale, ${locale.languageCode}', (t) async {
      final kept = CountingEmployment((_) => EmploymentReach.whole);
      await seedTerms(kept);
      await pumpEmployment(
        t,
        kept,
        scrolling(_section),
        held: const {WorkspacePermission.managePay},
        size: size,
        textScale: scale,
        locale: locale,
      );
      expect(find.descendant(of: _key('employment-today'), matching: find.textContaining('400')), findsOneWidget);
      expect(find.descendant(of: _key('employment-today'), matching: find.textContaining('P-17')), findsOneWidget);
      expect(t.widget<Text>(_key('employment-next')).data, contains('600'));
      expect(_key('employment-add'), findsOneWidget);
      expect(_key('employment-end'), findsOneWidget);
      expect(_key('employment-account-edit'), findsOneWidget);
      await t.ensureVisible(_key('employment-history'));
      await t.tap(_key('employment-history'));
      await settle(t);
      expect(_key('employment-history-3'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('viewPay reads the terms, whether an account is given, and changes nothing', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    await seedTerms(kept);
    await kept.store.saveAccount(
      space,
      const EmploymentChange(memberId: person, follows: 0, requestId: 'a'),
      holder: 'Mia Berg',
      iban: 'DE02120300000000202051',
      bic: '',
    );
    kept.reach = (_) => EmploymentReach.terms;
    await pumpEmployment(t, kept, scrolling(_section), held: const {WorkspacePermission.viewPay});
    expect(_key('employment-today'), findsOneWidget);
    expect(find.text('Bank account given'), findsOneWidget);
    expect(find.textContaining('DE02'), findsNothing);
    for (final act in ['employment-add', 'employment-end', 'employment-account-edit']) {
      expect(_key(act), findsNothing, reason: act);
    }
  });

  testWidgets('an owner without the two rights reads only whether an account is given', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.accountGiven);
    await seedTerms(kept);
    await pumpEmployment(t, kept, scrolling(_section));
    expect(find.text('Bank account missing'), findsOneWidget);
    expect(_key('employment-today'), findsNothing);
    expect(_key('employment-not-today'), findsNothing);
    expect(_key('employment-history'), findsNothing);
  });

  testWidgets('for everybody else, and with the feature off, there is no section and nothing is asked', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.none);
    await pumpEmployment(t, kept, scrolling(_section));
    expect(_key('employment-section'), findsNothing);
    expect(kept.reads, 0);
  });

  testWidgets('an amount and a start that are not given are said to be missing, never zero', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    kept.store.carryOver(space, person);
    await pumpEmployment(t, kept, scrolling(_section));
    expect(find.text('Amount not given'), findsOneWidget);
    expect(find.text('Start not known'), findsOneWidget);
    expect(find.textContaining('0.00'), findsNothing);
    expect(find.text('No change is planned'), findsOneWidget);
  });

  testWidgets('an account that did not pass its check carries that mark', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    await kept.store.saveAccount(
      space,
      const EmploymentChange(memberId: person, follows: 0, requestId: 'a'),
      holder: 'Mia Berg',
      iban: 'XY123',
      bic: '',
    );
    await pumpEmployment(t, kept, scrolling(_section));
    expect(_key('employment-account-unchecked'), findsOneWidget);
  });

  testWidgets('a failed read is said with a way to try again, not as no employment', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole)..readError = StateError('down');
    await pumpEmployment(t, kept, scrolling(_section));
    expect(_key('employment-not-today'), findsNothing);
    kept.readError = null;
    await seedTerms(kept);
    await t.tap(_key('employment-retry'));
    await settle(t);
    expect(_key('employment-today'), findsOneWidget);
  });

  testWidgets('while the app is filmed the amounts are hidden and no form opens', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    await seedTerms(kept);
    await pumpEmployment(t, kept, scrolling(_section), held: const {WorkspacePermission.managePay}, filmed: true);
    expect(find.textContaining('400'), findsNothing);
    expect(find.textContaining('P-17'), findsNothing);
    await t.tap(_key('employment-add'));
    await settle(t);
    expect(_key('employment-term-save'), findsNothing);
  });
}
