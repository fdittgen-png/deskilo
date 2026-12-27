// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The browser's tab and the window say which page of Me is open. Every address of Me the app registers is opened, at the
// desk and on a phone, and each has a name of its own before the app's: a page added without one, or with another's,
// fails here. A page put over another names the window and gives the name back; a conversation in the panel beside the
// list does not take the name of the page it stands in.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/core/ui/me_kit/me_page.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/directory_pages.dart';
import 'package:deskilo/features/directory/presentation/messenger/context_thread_screen.dart';
import 'package:deskilo/features/directory/presentation/messenger/space_inquiries_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/me_kit/me_host.dart';
import '../../features/me/me_app.dart';
import '../../helpers/which_me.dart';

/// Every address of Me, a conversation's with somebody in it.
final List<String> _addresses = [
  for (final rule in routeRules)
    if (rule.pattern == kMeHome || rule.pattern.startsWith('$kMeHome/'))
      rule.pattern.replaceFirst(':ref', 'user-9?name=Alice'),
];

/// The two that are opened with what their opener holds, and lead to Messages without it.
final Map<String, Future<void> Function(BuildContext context)> _opened = {
  contextThreadPage.path: (context) => contextThreadPage.open<void>(
    context,
    const ContextThreadScreen(
      kind: MessageContextKind.inquiryOut,
      contextId: 'inq-1',
      title: 'Atelier du Marché',
      subtitle: 'Your question',
    ),
  ),
  spaceInquiriesPage.path: (context) => spaceInquiriesPage.open<void>(
    context,
    const SpaceInquiriesScreen(workspaceId: 'ws-1', workspaceName: 'Kraftwerk'),
  ),
};

String _window(WidgetTester tester) => tester.widget<Title>(find.byKey(const ValueKey('window-title'))).title;

/// Lets a page build and tell its name: fixed frames, since a page that still reads never comes to rest.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Future<void> _go(WidgetTester tester, GoRouter router, String to) async {
  router.go(to);
  await _frames(tester);
}

void main() {
  for (final size in const [Size(1440, 1000), Size(390, 844)]) {
    testWidgets('every page of Me names the window, each its own way, at ${size.width.toInt()}', (tester) async {
      final router = await pumpMeApp(tester, workspace: twoSpaces(), size: size, extraOverrides: [newMe()]);
      final names = <String, String>{};
      for (final address in _addresses) {
        final path = Uri.parse(address).path;
        await _go(tester, router, '/me');
        if (_opened[path] case final open?) {
          unawaited(open(tester.element(find.byType(MePage).first)));
          await _frames(tester);
        } else {
          await _go(tester, router, address);
        }
        expect(currentRouteOf(router).path, path, reason: 'the page itself is what is asked about');
        names[path] = _window(tester);
      }
      expect(names, hasLength(greaterThan(15)));
      expect(
        [for (final e in names.entries) if (e.value == 'DesKilo' || !e.value.endsWith(' — DesKilo')) e.key],
        isEmpty,
        reason: 'pages whose tab says nothing: $names',
      );
      expect(names.values.toSet(), hasLength(names.length), reason: 'two pages with one name: $names');
    });
  }

  testWidgets('the four-tab Me names the window as its bar does', (tester) async {
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [oldMe()]);
    await _go(tester, router, '/me?tab=discover');
    expect(_window(tester), 'Discover — DesKilo');
  });

  testWidgets('a page put over another names the window and gives the name back', (tester) async {
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [newMe()]);
    await _go(tester, router, '/me/spaces');
    final before = _window(tester);
    unawaited(router.push('/me/formats'));
    await _frames(tester);
    expect(_window(tester), isNot(before));
    router.pop();
    await _frames(tester);
    expect(_window(tester), before);
  });

  testWidgets('a page in a panel leaves the name to the page it stands in; the page itself says it there too', (
    tester,
  ) async {
    Widget panel({required bool itself}) => PageNameScope(
      path: '/me/messages',
      child: Column(
        children: [
          Builder(builder: (context) => Text('named ${PageNameScope.nameOf(context)}')),
          Expanded(
            child: BesidePageTitle(
              shown: itself,
              child: const MePage(title: 'Alice', inPanel: true, child: SizedBox()),
            ),
          ),
        ],
      ),
    );
    await pumpInMe(tester, Scaffold(body: panel(itself: false)));
    expect(find.text('named null'), findsOneWidget);
    await pumpInMe(tester, Scaffold(body: panel(itself: true)));
    expect(find.text('named Alice'), findsOneWidget);
  });
}
