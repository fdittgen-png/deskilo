// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The table of the employees: what each line says, a total for each currency, who is named beside it, and the way to a
// person's employment, on a phone, a tablet and the desk.
import 'package:deskilo/app/desk_members/employees_desk.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/members/domain/employment.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../features/members/employment_kit.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Five people: two paid in euros, one in Swiss francs, one without an amount, and one whose employment is over.
Future<CountingEmployment> _seeded(EmploymentReach reach) async {
  final kept = CountingEmployment((_) => reach);
  Future<void> term(String id, {int? minor, String? currency, DateTime? until}) => kept.store.saveTerm(
    space,
    EmploymentChange(memberId: id, follows: 0, requestId: 'seed-$id'),
    validFrom: DateTime(2025, 6),
    validUntil: until,
    pay: EmploymentPay(monthlyAmountMinor: minor, currencyCode: currency, basis: '35 h', dueDay: 28),
  );
  await seedTerms(kept);
  await term('member-3', minor: 100000, currency: 'EUR');
  await term('member-4', minor: 500000, currency: 'CHF');
  await term('member-5');
  await term('member-6', minor: 900000, currency: 'EUR', until: DateTime(2026, 3));
  await kept.store.saveAccount(
    space,
    const EmploymentChange(memberId: person, follows: 0, requestId: 'seed-account'),
    holder: 'Mia Berg',
    iban: 'DE02120300000000202051',
    bic: '',
  );
  return kept;
}

/// Shows the page at its own address, as the app does.
Future<GoRouter> _pump(
  WidgetTester t,
  CountingEmployment kept, {
  required double width,
  Set<WorkspacePermission> held = const {WorkspacePermission.managePay},
  List<Override> more = const [],
}) async {
  final router = GoRouter(
    initialLocation: Routes.membersEmployees,
    routes: [
      GoRoute(
        path: Routes.membersEmployees,
        builder: (_, _) => const EmployeesScreen(),
        routes: [GoRoute(path: ':id', builder: (_, s) => EmployeeRecord(memberId: s.pathParameters['id']!))],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpEmployment(
    t,
    kept,
    Router.withConfig(config: router),
    held: held,
    size: Size(width, 900),
    more: [
      memberNamesProvider.overrideWith(
        (ref) async => {
          person: 'Mia Berg',
          'member-3': 'Jonas Falk',
          'member-4': 'Lea Roth',
          'member-5': 'Tom Wendt',
          'member-6': 'Ada Kern',
        },
      ),
      ...more,
    ],
  );
  await settle(t);
  return router;
}

void main() {
  for (final width in [390.0, 1024.0, 1440.0]) {
    testWidgets('the employees, a total for each currency and who is not in it, at $width', (t) async {
      await _pump(t, await _seeded(EmploymentReach.whole), width: width);
      for (final name in ['Mia Berg', 'Jonas Falk', 'Lea Roth']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      // 2,400 and 1,000 of today; the employment that is over and the terms to come are not in it
      expect(t.widget<Text>(_key('employees-total-EUR')).data, '€3,400.00 a month in all');
      expect(t.widget<Text>(_key('employees-total-CHF')).data, allOf(startsWith('CHF'), endsWith('5,000.00 a month in all')));
      final without = t.widget<Text>(_key('employees-without-amount')).data!;
      expect(without, contains('Tom Wendt'));
      expect(without, isNot(contains('Ada Kern')));
      await t.scrollUntilVisible(find.textContaining('Amount not given'), 200, scrollable: find.byType(Scrollable).last);
      expect(t.takeException(), isNull);
    });

    testWidgets('a line opens the employment of that person, at $width', (t) async {
      final router = await _pump(t, await _seeded(EmploymentReach.whole), width: width);
      await t.tap(find.text('Mia Berg').first);
      await settle(t);
      expect(router.state.uri.path, '${Routes.membersEmployees}/$person');
      expect(_key('employment-section'), findsOneWidget);
      expect(_key('employment-add'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('somebody without terms is chosen from the members, and their employment opens to be stated', (t) async {
    final router = await _pump(t, await _seeded(EmploymentReach.whole), width: 1440);
    await t.tap(_key('employees-add'));
    await settle(t);
    final choices = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('employees-add-'),
    );
    expect(choices, findsWidgets);
    final chosen = (t.widget(choices.first).key! as ValueKey<String>).value.substring('employees-add-'.length);
    await t.tap(choices.first);
    await settle(t);
    expect(router.state.uri.path, '${Routes.membersEmployees}/$chosen');
    expect(_key('employment-add'), findsOneWidget);
  });

  testWidgets('members that cannot be read are said, and no empty menu opens', (t) async {
    await _pump(
      t,
      await _seeded(EmploymentReach.whole),
      width: 390,
      more: [workspaceMembersProvider.overrideWith((ref) => throw StateError('unread'))],
    );
    await t.tap(_key('employees-add'));
    await settle(t);
    expect(find.textContaining(lookupAppLocalizations(const Locale('en')).readStateFailed), findsOneWidget);
  });

  testWidgets('whoever only sees the pay adds nobody and changes nothing', (t) async {
    await _pump(
      t,
      await _seeded(EmploymentReach.terms),
      width: 1440,
      held: {WorkspacePermission.viewPay},
    );
    expect(_key('employees-add'), findsNothing);
    await t.tap(find.text('Mia Berg').first);
    await settle(t);
    expect(_key('employment-section'), findsOneWidget);
    expect(_key('employment-add'), findsNothing);
    expect(_key('employment-account-edit'), findsNothing);
  });

  testWidgets('a read that fails says so and is read again on request', (t) async {
    final kept = await _seeded(EmploymentReach.whole)
      ..readError = StateError('down');
    await _pump(t, kept, width: 1024);
    expect(_key('employees-totals'), findsNothing);
    expect(_key('employees-none'), findsNothing);
    kept.readError = null;
    await t.tap(_key('records-retry'));
    await settle(t);
    expect(_key('employees-totals'), findsOneWidget);
  });

  test('the page asks for one of the two rights over pay', () {
    const pay = {WorkspacePermission.viewPay, WorkspacePermission.managePay};
    expect(routePermissions[Routes.membersEmployees], pay);
    expect(routePermissions['${Routes.membersEmployees}/:id'], pay);
  });
}
