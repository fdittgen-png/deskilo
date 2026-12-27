// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One person with three roles in the Demo: Dalia Okafor is a member of Studio Brighton, teaches there and is employed there.
// Her page shows the three together, and when her membership ends the task names the two that stay, with her classes.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoStudioDaliaMemberId;
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionPractitionersProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_studio.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps [key] once it is in view, and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Dalia is member, teacher and employed; her membership ends and the other two stay', (tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final demo = await pumpDemoStudio(
      tester,
      await enterDemoStudio(tester),
      location: Routes.member(demoStudioDaliaMemberId),
    );
    expect(_key('person-role-member'), findsOneWidget);
    expect(_key('person-role-employed'), findsOneWidget);
    expect(_key('member-role-teacher-demo-studio-dalia'), findsOneWidget);

    await _tap(tester, 'member-page-end-membership');
    expect(_key('roles-left-teacher'), findsOneWidget);
    expect(_key('roles-left-classes'), findsOneWidget);
    expect(_key('roles-left-employed'), findsOneWidget);
    await _tap(tester, 'end-membership-confirm');
    expect(_key('person-role-member'), findsNothing);
    final teachers = await demo.refresh(sessionPractitionersProvider(demoStudioSpaceId).future);
    expect(teachers.singleWhere((t) => t.id == 'demo-studio-dalia').retired, isFalse);
  });
}
