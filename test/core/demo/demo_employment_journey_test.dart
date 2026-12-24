// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's employees in the reference business, by role: the owner reads who is employed and what it comes to, raises
// somebody's pay and reports them away; the administrator sees her own terms and nobody else's; the bookkeeper sees the
// pay and changes nothing.
import 'package:deskilo/app/desk_members/demo_employment.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/demo_practice_owner_walk.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

/// Enough frames for a page or a sheet.
Future<void> _frames(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key] after bringing it into view.
Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.pump();
  await t.tap(_key(key));
  await _frames(t);
}

/// Opens the reference business as [persona].
Future<(DemoJourney, ProviderContainer, GoRouter)> _open(WidgetTester t, String persona, Size size) =>
    openDemoSpaceAsOwner(t, space: 'pezenas', size: size, persona: persona);

void main() {
  for (final size in const [Size(390, 844), Size(1024, 800), Size(1440, 900)]) {
    final width = size.width.toInt();

    testWidgets('the owner reads the employees and gives one of them new terms, at $width', (t) async {
      final (_, container, router) = await _open(t, 'owner', size);
      router.go(Routes.membersEmployees);
      await _frames(t);
      expect(find.text('Chiara Rossi'), findsWidgets);
      expect(find.text('Elise Fontaine'), findsWidgets);
      expect(t.widget<Text>(_key('employees-total-EUR')).data, _en.employeesTotal('€3,400.00'));
      await t.tap(find.text('Elise Fontaine').first);
      await _frames(t);
      expect(find.text(_en.employmentAccountMissing), findsWidgets);
      await _tap(t, 'employment-add');
      // the day and the month the same number, so that it reads alike however the app writes a date
      final now = container.read(clockProvider).now();
      final first = DateTime(now.year, now.month + 1);
      await t.enterText(
        find.descendant(of: _key('employment-first'), matching: find.byType(EditableText)).first,
        '${first.month}/${first.month}/${first.year}',
      );
      await t.enterText(
        find.descendant(of: _key('employment-amount'), matching: find.byType(EditableText)).first,
        '1200',
      );
      await _tap(t, 'employment-term-save');
      final elise = await container
          .read(employmentRepositoryProvider)
          .of(demoFirstSpaceId, demoEmployeeWithoutAccount);
      expect(elise.terms!.last.pay.monthlyAmountMinor, 120000);
      expect(elise.terms, hasLength(2), reason: 'the terms before end the day before');
    });

    testWidgets('the administrator reads her own terms, no list and nobody else, at $width', (t) async {
      final (_, container, router) = await _open(t, 'admin', size);
      router.go(Routes.membersEmployees);
      await _frames(t);
      expect(router.state.uri.path, isNot(Routes.membersEmployees));
      router.go('/members/$demoEmployeeWithoutAccount');
      await _frames(t);
      expect(_key('employment-section'), findsNothing);
      router.go('/members/$demoEmployee');
      await _frames(t);
      await t.scrollUntilVisible(_key('employment-section'), 200, scrollable: find.byType(Scrollable).last);
      expect(_key('employment-add'), findsNothing);
      await expectLater(container.read(employmentRepositoryProvider).all(demoFirstSpaceId), throwsA(anything));
    });
  }

  testWidgets('a bookkeeper sees the pay and changes none of it', (t) async {
    final (journey, container, router) = await _open(t, 'member', const Size(1440, 900));
    // the owner gives the accountant's role to Bruno on the roles page
    journey.fixture.roles.assignments['demo-role-accountant'] = [DemoPersona.member.memberId];
    container.invalidate(workspaceRoleAssignmentsProvider);
    await _frames(t);
    expect(container.read(myPermissionsProvider), contains(WorkspacePermission.viewPay));
    expect(container.read(myPermissionsProvider), isNot(contains(WorkspacePermission.managePay)));
    router.go(Routes.membersEmployees);
    await _frames(t);
    expect(_key('employees-total-EUR'), findsOneWidget);
    expect(_key('employees-add'), findsNothing);
    await t.tap(find.text('Chiara Rossi').first);
    await _frames(t);
    expect(_key('employment-section'), findsOneWidget);
    expect(_key('employment-add'), findsNothing);
    expect(_key('employment-account-edit'), findsNothing);
  });

  testWidgets('reported away by the owner and back again, and the person reads both in Me', (t) async {
    final (journey, _, _) = await _open(t, 'owner', const Size(1440, 900));
    final personas = journey.root.read(demoSessionControllerProvider.notifier);

    /// Goes to [path] in the Demo as it is shown now.
    Future<void> go(String path) async {
      final context = t.element(find.byType(Navigator).last);
      GoRouter.of(context).go(path);
      await _frames(t);
    }

    final bruno = DemoPersona.member.memberId;
    await go('/members/$bruno');
    await _tap(t, 'person-absence-report');
    await _tap(t, 'absence-kind-sick');
    await _tap(t, 'absence-report-send');
    expect(_key('person-absences-none'), findsNothing);

    personas.viewAs(DemoPersona.member);
    await _frames(t);
    await go(Routes.myAbsences);
    expect(find.text(_en.absenceStateInForce), findsOneWidget, reason: 'he reads that he is reported away');
    await t.tap(find.text(_en.absenceStateInForce));
    await _frames(t);
    expect(find.textContaining(_en.absenceKindSick), findsWidgets, reason: 'the page of his own absence says why');

    personas.viewAs(DemoPersona.owner);
    await _frames(t);
    await go('/members/$bruno');
    final back = find.byWidgetPredicate((w) => '${w.key}'.contains('absence-back-'));
    await t.ensureVisible(back.first);
    await t.tap(back.first);
    await _frames(t);
    await _tap(t, 'absence-back-send');
    expect(_key('person-absences-none'), findsOneWidget);

    personas.viewAs(DemoPersona.member);
    await _frames(t);
    await go(Routes.myAbsences);
    expect(find.text(_en.absenceStateInForce), findsNothing, reason: 'he is back');
    expect(find.text(_en.absenceStateEnded), findsOneWidget, reason: 'and reads that it ended');
  });
}
