// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4844 -- at the desk, Help & about was drawn above whichever settings
// section was chosen, pushing it below the fold. It is now one of the
// listed sections: the chosen one is on top. On a phone its rows stay loose
// at the end of the page, as before.
import 'package:deskilo/features/profile/presentation/widgets/settings_task_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(
      body: SettingsTaskPane(pane: 'personal', children: [
        ListTile(key: ValueKey('back'), title: Text('Back to Me')),
        SettingsTaskSection(id: 'membership', title: 'My membership', children: [
          ListTile(key: ValueKey('membership-row'), title: Text('Status')),
        ]),
        SettingsLooseSection(id: 'about', title: 'Help & about', children: [
          ListTile(key: ValueKey('about-row'), title: Text('Version')),
        ]),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('at the desk the chosen section is on top and Help & about is '
      'a section of its own', (tester) async {
    await _pump(tester, const Size(1440, 900));
    expect(find.byKey(const ValueKey('settings-personal-section-about')), findsOneWidget);
    expect(find.byKey(const ValueKey('about-row')).hitTestable(), findsNothing);
    final shown = tester.getRect(find.byKey(const ValueKey('settings-personal-shown')));
    final row = tester.getRect(find.byKey(const ValueKey('membership-row')));
    expect(row.top - shown.top, lessThan(200));

    await tester.tap(find.byKey(const ValueKey('settings-personal-section-about')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('about-row')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('membership-row')).hitTestable(), findsNothing);
  });

  testWidgets('on a phone its rows stay loose at the end, outside the index', (tester) async {
    await _pump(tester, const Size(400, 900));
    expect(find.byKey(const ValueKey('settings-link-about')), findsNothing);
    expect(find.byKey(const ValueKey('settings-link-membership')), findsOneWidget);
    expect(find.byKey(const ValueKey('about-row')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('about-row'))).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('membership-row'))).dy),
    );
  });
}
