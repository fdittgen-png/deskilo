// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The personal shell (the `personalShell` flag on): Me is five route-owned
// destinations — the bar on a phone, a rail from 840, a sidebar from 1200,
// the navigation menu when the bar has no room — each branch keeping its
// stack across a switch and a reselect; every legacy personal address keeps
// its meaning at its new one (NAV-02), and off, every new address leads back
// to the legacy screen. A personal-only account with no space at all opens
// its account, help and sign-out (NAV-01). The layer wears the personal
// tokens under the shell; a space keeps its own.
import 'dart:io';

import 'package:deskilo/app/shell/shell_screen.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/theme/personal_theme.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/account_messenger_screen.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_dock.dart';
import 'package:deskilo/features/me/presentation/me_personal_shell.dart';
import 'package:deskilo/features/me/presentation/me_shell.dart';
import 'package:deskilo/features/me/providers/me_providers.dart' show meCalendarRepositoryProvider;
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

const _phone = Size(390, 844);

Future<GoRouter> _pumpOn(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
  FakeMessengerRepository? messenger,
  FakeAccountContactRepository? contacts,
  Size size = _phone,
}) =>
    pumpMeApp(
      tester,
      workspace: workspace ?? FakeWorkspaceRepository(workspaces: []),
      messenger: messenger,
      contacts: contacts,
      size: size,
      extraOverrides: [
        personalShellEnabledProvider.overrideWithValue(true),
        // #4921 -- Calendar is a destination: the walk opens it, on an empty calendar.
        meCalendarRepositoryProvider.overrideWithValue(const _EmptyCalendar()),
      ],
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Acts on what [finder] finds as a screen reader does: on its words, without a touch at its place.
void _act(WidgetTester tester, Finder finder) {
  final node = tester.getSemantics(finder);
  tester.semantics.tap(find.semantics.byPredicate((found) => found.id == node.id));
}

/// Turns a page to its view [key]: it is in sight where all of them have room, behind the chosen one elsewhere.
Future<void> _view(WidgetTester tester, String key) async {
  if (_key(key).evaluate().isEmpty) await _tap(tester, _key('me-choice-menu'));
  await _tap(tester, _key(key));
}

void main() {
  testWidgets('a phone has the five destinations in a bar; a switch restores '
      'a branch\'s stack and a reselect keeps it', (tester) async {
    final router = await _pumpOn(tester);
    expect(router.state.uri.path, '/me');
    expect(_key('me-shell'), findsOneWidget);
    expect(_key('me-bar'), findsOneWidget);
    expect(find.byType(MeShell), findsNothing, reason: 'the legacy shell is off');
    for (final tab in MeTab.navigation) {
      await _tap(tester, _key(tab.destinationKey));
      expect(router.state.uri.path, tab.path, reason: tab.wire);
      expect(_key(tab.destinationKey), findsOneWidget);
    }
    // #4921 -- My data is in the avatar menu, not the bar.
    expect(_key(MeTab.data.destinationKey), findsNothing);
    await _tap(tester, _key('me-profile-settings'));
    await _tap(tester, _key('me-menu-data'));
    expect(router.state.uri.path, MeTab.data.path);
    expect(_key('finances-tabs'), findsOneWidget,
        reason: 'My data opens on the finances');
    expect(tester.widget<MeBar>(_key('me-bar')).selectedIndex, isNull,
        reason: 'an avatar-menu page selects no destination');
    // A page over the Messages branch: its own header, no competing bar.
    await goTo(tester, router, '/me/messages/new?source=&name=');
    expect(find.byType(AccountMessengerScreen), findsOneWidget);
    expect(_key('me-bar'), findsNothing);
    expect(_key('me-scope-badge'), findsNothing);
    await goTo(tester, router, '/me');
    expect(_key('me-bar'), findsOneWidget);
    await _tap(tester, _key('me-tab-messages'));
    expect(router.state.uri.path, '/me/messages/new',
        reason: 'the switch restores the branch\'s stack');
    await goTo(tester, router, '/me/discover');
    await _tap(tester, _key('me-tab-discover'));
    expect(router.state.uri.path, '/me/discover',
        reason: 'a reselect keeps the branch where it is');
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy tab links open their destinations; an unknown tab is '
      'Overview', (tester) async {
    final router = await _pumpOn(tester);
    expect(await goTo(tester, router, '/me?tab=discover'), '/me/discover');
    expect(await goTo(tester, router, '/me?tab=messages'), '/me/messages');
    expect(await goTo(tester, router, '/me?tab=me'), '/me/account');
    expect(_key('me-account-list'), findsOneWidget);
    expect(await goTo(tester, router, '/me?tab=home'), '/me');
    expect(await goTo(tester, router, '/me?tab=nowhere'), '/me');
    expect(_key('me-home-empty'), findsOneWidget);
  });

  testWidgets('NAV-02: legacy personal routes keep their exact target and '
      'parameters at their new addresses', (tester) async {
    final router = await _pumpOn(tester, workspace: twoSpaces());
    expect(await goTo(tester, router, '/account-activity?workspace=ws-1'),
        '/me/data?view=finances&workspace=ws-1');
    expect(_key('finances-tabs'), findsOneWidget);
    expect(
      await goTo(tester, router,
          '/account-messages?source=https%3A%2F%2Fa.example&recipient=u-2&name=Jane'),
      '/me/messages/u-2?source=https%3A%2F%2Fa.example&name=Jane',
    );
    expect(await goTo(tester, router, '/account-messages?source=x'),
        '/me/messages/new?source=x');
    expect(find.byType(AccountMessengerScreen), findsOneWidget);
    expect(await goTo(tester, router, '/profiles'), '/me/spaces');
    // #2554 — My spaces by host; this server's management one tap below.
    expect(_key('my-spaces-list'), findsOneWidget);
    expect(await goTo(tester, router, '/connections'), '/me/account/connections');
    expect(await goTo(tester, router, '/me/messages/thread'), '/me',
        reason: 'the named messenger pages match before :ref and fall back '
            'without their argument');
  });

  testWidgets('the shell off: every personal-shell address leads to the '
      'legacy screen that holds the same thing', (tester) async {
    final router =
        await pumpMeApp(tester, workspace: twoSpaces(), size: _phone, extraOverrides: [oldMe()]);
    expect(await goTo(tester, router, '/me/spaces'), '/me');
    expect(find.byType(MeShell), findsOneWidget);
    expect(await goTo(tester, router, '/me/discover'), '/me?tab=discover');
    expect(await goTo(tester, router, '/me/messages'), '/me?tab=messages');
    expect(await goTo(tester, router, '/me/account'), '/me?tab=me');
    expect(_key('me-account-list'), findsOneWidget);
    expect(await goTo(tester, router, '/me/account/connections'), '/connections');
    expect(await goTo(tester, router, '/me/messages/new?source=s'),
        '/account-messages?source=s');
    expect(await goTo(tester, router, '/me/messages/u-2?source=s&name=n'),
        '/account-messages?source=s&name=n&recipient=u-2');
    expect(await goTo(tester, router, '/me/data?view=finances&workspace=ws-1'),
        '/account-activity?workspace=ws-1');
    expect(await goTo(tester, router, '/me/data'), '/account-activity');
    expect(find.byType(MePersonalShell), findsNothing);
  });

  testWidgets('NAV-01: a personal-only account with no space opens its '
      'account, help and sign-out', (tester) async {
    final router = await _pumpOn(tester);
    expect(await goTo(tester, router, '/me/account'), '/me/account');
    expect(_key('me-account-list'), findsOneWidget);
    expect(_key('me-sign-out'), findsOneWidget);
    expect(_key('me-privacy'), findsOneWidget);
    await tapIn(tester, 'me-account-list', _key('me-help'));
    expect(router.state.uri.path, '/me/account',
        reason: 'help opens outside; the page stays');
    expect(tester.takeException(), isNull);
    // the page of this shell, and the tab of the one it replaces
    for (final file in ['me_account_page.dart', 'me_account_tab.dart']) {
      final source = File('lib/features/me/presentation/$file').readAsStringSync();
      for (final forbidden in [
        'workspace_providers.dart',
        'workspace_feature.dart',
        'currentWorkspaceProvider',
      ]) {
        expect(source, isNot(contains(forbidden)),
            reason: 'the account needs no workspace: $file, $forbidden');
      }
    }
  });

  testWidgets('the account utility opens from the one avatar and Back '
      'returns to the branch', (tester) async {
    final router = await _pumpOn(tester);
    await goTo(tester, router, '/me/discover');
    await _tap(tester, _key('me-profile-settings'));
    await _tap(tester, _key('me-menu-account'));
    expect(router.state.uri.path, '/me/account');
    expect(_key('me-account-list'), findsOneWidget);
    expect(_key('me-scope-badge'), findsNothing,
        reason: 'a page over a branch brings its own header');
    await _tap(tester, find.byType(BackButton));
    expect(router.state.uri.path, '/me');
    expect(_key('me-scope-badge'), findsOneWidget);
  });

  testWidgets('a wide window keeps a sidebar, a medium one a rail, a phone '
      'the bar', (tester) async {
    final router = await _pumpOn(tester, size: const Size(1300, 900));
    expect(_key('me-sidebar'), findsOneWidget);
    expect(_key('me-bar'), findsNothing);
    expect(_key('me-scope-badge'), findsOneWidget,
        reason: 'the dock opens on the person and names the Personal scope');
    await _tap(tester, _key('me-tab-discover'));
    expect(router.state.uri.path, '/me/discover');
    expect(tester.widget<MeDock>(find.byType(MeDock)).current, MeTab.discover);
    await _tap(tester, _key('me-profile-settings'));
    expect(_key('me-utility-help'), findsOneWidget);
    expect(_key('me-menu-account'), findsOneWidget);
    expect(_key('me-menu-data'), findsOneWidget);
    await tester.tapAt(const Offset(1200, 800));
    await tester.pumpAndSettle();
    await _resize(tester, const Size(1000, 900));
    expect(_key('me-sidebar'), findsNothing);
    expect(_key('me-rail'), findsOneWidget);
    expect(_key('me-bar'), findsNothing);
    await _tap(tester, _key('me-tab-messages'));
    expect(router.state.uri.path, '/me/messages');
    expect(tester.getSize(_key('me-rail')).width, MeLayout.dockCompactWidth);
    await _resize(tester, _phone);
    expect(_key('me-rail'), findsNothing);
    expect(_key('me-bar'), findsOneWidget);
    expect(router.state.uri.path, '/me/messages',
        reason: 'a resize changes the chrome, never the destination');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short window has no bar: the destinations are in the '
      'navigation menu', (tester) async {
    final router = await _pumpOn(tester, size: const Size(800, 400));
    expect(_key('me-bar'), findsNothing);
    expect(_key('me-rail'), findsNothing);
    await _tap(tester, find.byTooltip('Open navigation menu'));
    expect(_key('me-drawer'), findsOneWidget);
    for (final tab in MeTab.navigation) {
      expect(_key(tab.destinationKey), findsOneWidget, reason: tab.wire);
    }
    // The avatar menu's entries follow the destinations, below the fold of a short window.
    await tester.scrollUntilVisible(_key('me-menu-data'), 100,
        scrollable: find.descendant(of: _key('me-drawer'), matching: find.byType(Scrollable)));
    await _tap(tester, _key('me-menu-data'));
    expect(router.state.uri.path, '/me/data');
    expect(_key('me-drawer'), findsNothing);
  });

  testWidgets('a second tap on a line of the menu, while it slides shut, keeps '
      'the page the first one opened', (tester) async {
    final semantics = tester.ensureSemantics();
    final router = await _pumpOn(tester);
    // whoever chose the menu has it on a phone too, every line of it in sight
    await ProviderScope.containerOf(tester.element(find.byType(MePersonalShell)))
        .read(navigationStyleControllerProvider.notifier)
        .set(NavigationStyle.menu);
    await tester.pumpAndSettle();
    expect(_key('me-bar'), findsNothing);
    // a finger stops the menu where it touches it, a screen reader acts on a line without touching it
    for (final spoken in [false, true]) {
      Future<void> act(String line) async => spoken ? _act(tester, _key(line)) : await tester.tap(_key(line));
      await goTo(tester, router, '/me');
      for (final (line, path) in [
        (MeTab.discover.destinationKey, MeTab.discover.path),
        ('me-menu-data', MeTab.data.path),
        ('me-menu-account', MeTab.me.path),
      ]) {
        await _tap(tester, _key('me-open-menu'));
        await act(line);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(_key(line).hitTestable(), findsOneWidget,
            reason: 'the menu is still on its way: $line');
        await act(line);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$path, by a screen reader: $spoken');
        expect(router.state.uri.path, path);
        expect(_key('me-shell'), findsOneWidget, reason: 'the page stays: $path');
        expect(_key('me-drawer'), findsNothing);
      }
    }
    semantics.dispose();
  });

  testWidgets('the Messages badge counts unread before the branch is opened',
      (tester) async {
    final messenger = FakeMessengerRepository()
      ..inboxRows.add({
        'context_kind': 'account',
        'context_id': 'new',
        'title': 'New',
        'unread': 124,
      });
    await _pumpOn(tester, messenger: messenger);
    expect(
      find.descendant(of: _key('me-tab-messages'), matching: find.text('99+')),
      findsOneWidget,
    );
  });

  testWidgets('#2556: on a phone an opened conversation is the focused page '
      '— its own header and Back, no bar — and a person picked for a new '
      'discussion opens there too', (tester) async {
    final messenger = FakeMessengerRepository()
      ..inboxRows.add({
        'context_kind': 'account',
        'context_id': 'c-ana',
        'title': 'Ana',
        'peer_id': 'ana',
        'last_at': '2026-07-15T08:00:00Z',
      });
    final contacts = FakeAccountContactRepository()
      ..reachable.add(const ReachablePerson(
        workspaceId: 'ws-1',
        workspaceName: 'Pézenas',
        id: 'bea',
        name: 'Bea',
      ));
    final router =
        await _pumpOn(tester, messenger: messenger, contacts: contacts);
    await goTo(tester, router, '/me/messages');
    expect(_key('me-bar'), findsOneWidget);
    await _tap(tester, _key('inbox-entry-c-ana'));
    expect(_key('context-thread'), findsOneWidget);
    expect(_key('me-bar'), findsNothing);
    expect(_key('me-scope-badge'), findsNothing, reason: 'one header');
    await _tap(tester, _key('context-thread-back'));
    expect(_key('me-bar'), findsOneWidget);
    expect(_key('unified-inbox'), findsOneWidget);

    await _tap(tester, _key('unified-inbox-people'));
    expect(router.state.uri.path, '/me/messages/new');
    final bea = _key('reachable-person--ws-1-bea');
    await tester.scrollUntilVisible(
      bea,
      200,
      // the page's own list: the head over it scrolls by itself where the window is low
      scrollable: find
          .descendant(
            of: find.descendant(
              of: find.byType(AccountMessengerScreen),
              matching: find.byType(ListView),
            ),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await _tap(tester, bea);
    expect(router.state.uri.path, '/me/messages');
    expect(_key('context-thread'), findsOneWidget);
    expect(find.text('Bea'), findsOneWidget);
    expect(_key('me-bar'), findsNothing);
  });

  testWidgets('My data switches its view through the route', (tester) async {
    final router = await _pumpOn(tester);
    expect(await goTo(tester, router, '/me/data'), '/me/data');
    expect(_key('finances-tabs'), findsOneWidget);
    await _view(tester, 'me-data-view-reservations');
    expect(router.state.uri.toString(), '/me/data?view=reservations');
    expect(_key('me-data-reservations'), findsOneWidget);
    await _view(tester, 'me-data-view-profile');
    expect(router.state.uri.toString(), '/me/data?view=profile');
    expect(_key('settings-photo'), findsOneWidget);
    expect(await goTo(tester, router, '/me/data?view=finances'),
        '/me/data?view=finances');
    expect(_key('finances-tabs'), findsOneWidget);
  });

  testWidgets('the layer wears the personal tokens under the shell; a space '
      'keeps its own', (tester) async {
    final router = await _pumpOn(tester, workspace: twoSpaces());
    await goTo(tester, router, '/me');
    final me = tester.element(find.byType(MePersonalShell));
    // #4921 -- Me wears the Me tokens, and the personal table it carries is in Me's colours.
    expect(Theme.of(me).colorScheme.primary, MeTokens.light.accent);
    expect(Theme.of(me).scaffoldBackgroundColor, MeTokens.light.canvas);
    expect(Theme.of(me).extension<MeTokens>(), same(MeTokens.light));
    expect(PersonalTheme.of(me).primary, MeTokens.light.accent);
    await goTo(tester, router, '/reserve');
    final space = tester.element(find.byType(ShellScreen));
    expect(Theme.of(space).colorScheme.primary, isNot(MeTokens.light.accent));
    expect(Theme.of(space).extension<PersonalTheme>(), isNull);
    expect(Theme.of(space).extension<MeTokens>(), isNull);
  });
}

/// A calendar with no dates, for the walk through the destinations.
class _EmptyCalendar implements MeCalendarRepository {
  const _EmptyCalendar();

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      const MeCalendarPage([]);
}
