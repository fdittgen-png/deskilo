// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4844 -- at the desk, Help & about was drawn above whichever settings
// section was chosen, pushing it below the fold. It is one of the sections:
// #4795 -- at the desk each section is a card of the page, in columns, with
// its name and the line on its state. On a phone its rows stay loose at the
// end of the page, under their heading.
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
        SettingsTaskSection(id: 'membership', title: 'My membership', summary: 'Owner', children: [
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
  testWidgets('at the desk every section is a card, side by side, Help & '
      'about one of them', (tester) async {
    await _pump(tester, const Size(1440, 900));
    final membership = find.byKey(const ValueKey('settings-personal-section-membership'));
    final about = find.byKey(const ValueKey('settings-personal-section-about'));
    expect(find.byKey(const ValueKey('membership-row')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('about-row')).hitTestable(), findsOneWidget);
    // Two cards on one row, read from the start.
    expect(tester.getTopLeft(about).dy, tester.getTopLeft(membership).dy);
    expect(tester.getTopLeft(about).dx, greaterThan(tester.getTopRight(membership).dx));
    // Each card names its section; the membership card says where the reader stands.
    expect(find.descendant(of: membership, matching: find.text('My membership')), findsOneWidget);
    expect(find.descendant(of: membership, matching: find.text('Owner')), findsOneWidget);
    expect(find.descendant(of: about, matching: find.text('Help & about')), findsOneWidget);
    // The phone's index is not drawn.
    expect(find.byKey(const ValueKey('settings-link-membership')), findsNothing);
  });

  testWidgets('at a phone width the summary is not drawn', (tester) async {
    await _pump(tester, const Size(400, 900));
    expect(find.text('Owner'), findsNothing);
  });

  testWidgets('on a phone its rows stay loose at the end, outside the index', (tester) async {
    await _pump(tester, const Size(400, 900));
    expect(find.byKey(const ValueKey('settings-link-about')), findsNothing);
    expect(find.text('Help & about'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-link-membership')), findsOneWidget);
    expect(find.byKey(const ValueKey('about-row')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('about-row'))).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('membership-row'))).dy),
    );
  });
}
