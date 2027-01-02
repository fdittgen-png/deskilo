// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Each entry of the menu is a link to its page, so the browser opens it in a
// new tab; a plain press still goes where the entry goes.
import 'package:deskilo/app/shell/desk_rail.dart';
import 'package:deskilo/app/shell/shell_drawer_entries.dart';
import 'package:deskilo/app/shell/shell_drawer_tiles.dart';
import 'package:deskilo/app/shell/shell_nav_groups.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/link.dart';

import '../../helpers/pump_app.dart';

/// The addresses of the links on screen.
List<String> _links(WidgetTester tester) => [for (final link in tester.widgetList<Link>(find.byType(Link))) '${link.uri}'];

void main() {
  testWidgets('the rail, its flyout and the drawer link to their pages', (tester) async {
    final pressed = <String>[];
    DrawerEntry entry(String key) => DrawerEntry(key, Icons.circle, key, () => pressed.add(key), route: '/$key');
    await pumpApp(
      tester,
      DeskRail(
        destinations: [entry('home')],
        groups: [NavGroup('sales', 'Sales', Icons.folder_outlined, [entry('quotes')])],
        account: const [],
        active: (entry: 'home', place: null, shortcut: false),
        badgeOf: (_) => 0,
        onBackToMe: () {},
      ),
      size: const Size(1024, 700),
    );
    expect(_links(tester), ['/home']);
    await tester.tap(find.byKey(const ValueKey('rail-home')));
    await tester.tap(find.byKey(const ValueKey('rail-group-sales')));
    await tester.pumpAndSettle();
    expect(_links(tester), unorderedEquals(['/home', '/quotes']));
    await tester.tap(find.byKey(const ValueKey('rail-quotes')));
    await tester.pumpAndSettle();
    expect(pressed, ['home', 'quotes']);

    await pumpApp(tester, Material(child: DrawerTile(entry: entry('orders'), selected: false, badge: 0)));
    expect(_links(tester), ['/orders']);
    await tester.tap(find.byKey(const ValueKey('orders')));
    expect(pressed.last, 'orders');
  });
}
