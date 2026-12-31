// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5830 -- on the web the sign-in opens without the rest of the app. This file holds what must stay out of the first
// download, which addresses open on the sign-in alone (none that the whole app would open to somebody signed out), and
// that the person reaches the page they came for: after signing in, after a fetch that failed, and after a reload.
import 'dart:async';

import 'package:deskilo/app/entry_intent.dart';
import 'package:deskilo/app/entry_intents.dart';
import 'package:deskilo/app/front_door.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/route_policy.dart';
import 'package:deskilo/app/whole_app_gate.dart';
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/routes.dart' show kHomeAddress;
import 'package:deskilo/core/storage/entry_intent_store.dart';
import 'package:deskilo/core/theme/theme_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/presentation/screens/auth_screen.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/first_download.dart';
import '../helpers/mock_providers.dart';

/// How many files of lib/ the sign-in may need, of some four thousand. More is a part of the app that came along.
const _mostFiles = 850;

final _page = Uri.parse('https://example.org/deskilo/');

bool _opens(String address, {Uri? page, bool signedIn = false, bool inDemo = false}) =>
    opensOnSignIn(Uri.parse(address), page: page ?? _page, signedIn: signedIn, inDemo: inDemo);

/// The sign-in in front of the app on a device of its own.
class _Door {
  _Door(this.tester, {FakeAuthRepository? auth, InMemoryEntryIntentStore? store})
    : auth = auth ?? FakeAuthRepository(),
      store = store ?? InMemoryEntryIntentStore();

  final WidgetTester tester;
  final FakeAuthRepository auth;
  final InMemoryEntryIntentStore store;

  /// Where the whole app was opened.
  final opened = <Uri>[];
  int fetches = 0;
  Future<void> Function() fetch = () async {};

  Future<void> open(String asked, {bool signIn = true}) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          sessionSourceFromAuth,
          authRepositoryProvider.overrideWithValue(auth),
          entryIntentStoreProvider.overrideWithValue(store),
          backendSettingsStoreProvider.overrideWithValue(InMemoryBackendSettingsStore()),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
          themeStoreProvider.overrideWithValue(InMemoryThemeStore()),
          realClockProvider.overrideWithValue(FixedClock(kTestNow)),
          wholeAppLoaderProvider.overrideWithValue(() {
            fetches++;
            return fetch();
          }),
        ],
        child: FrontDoor(asked: Uri.parse(asked), signIn: signIn, open: opened.add),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signIn() async {
    await tester.enterText(find.byType(TextFormField).at(0), 'flo@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret12345');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> tap(Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }
}

void main() {
  group('the first download', () {
    final reached = firstDownload('lib/main.dart');

    test('holds the sign-in and not the app', () {
      expect(reached, contains('lib/features/auth/presentation/screens/auth_screen.dart'), reason: 'the way is followed');
      for (final heavy in ['lib/app/whole_app.dart', 'lib/app/app.dart', 'lib/app/router.dart', 'lib/core/demo/demo_scope.dart']) {
        expect(reached.containsKey(heavy), isFalse, reason: reached.containsKey(heavy) ? wayTo(reached, heavy) : null);
      }
    });

    test('has no page of another feature, and stays small', () {
      final own = [for (final path in reached.keys) if (path.startsWith('lib/')) path];
      final pages = [for (final path in own) if (path.contains('/presentation/') && path.startsWith('lib/features/') && !path.startsWith('lib/features/auth/')) path];
      expect(pages, isEmpty, reason: pages.take(5).map((path) => wayTo(reached, path)).join('\n\n'));
      expect(own.length, lessThanOrEqualTo(_mostFiles));
    });
  });

  group('the sign-in alone opens', () {
    test('for the bare address, its own, and a page that asks to sign in', () {
      for (final address in ['', '/', '/auth', '/money', '/plan', '/sessions/roster', '/me']) {
        expect(_opens(address), isTrue, reason: address);
      }
    });

    test('for nobody who is signed in, is in the Demo, or comes back from a sign-in', () {
      expect(_opens('/money', signedIn: true), isFalse);
      expect(_opens('/auth', inDemo: true), isFalse);
      for (final sentBack in ['code=1', 'error=access_denied', 'token_hash=1&type=signup', 'deskilo_flow=1']) {
        expect(_opens('', page: _page.replace(query: sentBack)), isFalse, reason: sentBack);
      }
      // A mark of the hosting page is no sign-in.
      expect(_opens('', page: _page.replace(query: 'source=pwa')), isTrue);
    });

    test('for no address the whole app has to read first', () {
      for (final address in [
        '/demo', '/auth?demo=1', '/?demo=1', '/join?code=ABC', 'deskilo://join?code=ABC', '/money?token=1', '/help', '/server', '/nowhere',
      ]) {
        expect(_opens(address), isFalse, reason: address);
      }
    });

    test('only where the whole app would show somebody signed out the sign-in', () {
      const signedOut = RouteFacts(auth: AuthFact.signedOut);
      var opened = 0;
      for (final rule in routeRules) {
        final path = rule.pattern.replaceAll(RegExp(':[a-zA-Z]+'), 'x');
        if (!_opens(path)) continue;
        opened++;
        expect(settleDestination(RouteRequest.parse(path), signedOut).redirect ?? path, '/auth', reason: path);
      }
      expect(opened, greaterThan(100));
    });
  });

  testWidgets('the sign-in opens while the app is on its way, and the app is fetched behind it once', (tester) async {
    final fetch = Completer<void>();
    final door = _Door(tester)..fetch = () => fetch.future;
    await door.open('');
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(door.fetches, 1);
    expect(door.opened, isEmpty);
    expect(door.store.writes, 0, reason: 'nobody asked for a page');
  });

  testWidgets('who signs in goes on to the page they came for, and it waits on the device until then', (tester) async {
    final door = _Door(tester);
    await door.open('/money?topic=dues');
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(EntryIntentDraft.decode(door.store.value!)!.intent.destination, '/money?topic=dues');
    await door.signIn();
    expect(door.opened, [Uri.parse('/money?topic=dues')]);
    expect(door.store.value, isNotNull, reason: 'the whole app spends it when the person arrives');
  });

  testWidgets('a reload before the sign-in is done still leads to that page', (tester) async {
    final store = InMemoryEntryIntentStore();
    await _Door(tester, store: store).open('/money');
    final again = _Door(tester, store: store);
    await again.open('/auth');
    await again.signIn();
    expect(again.opened, [Uri.parse('/money')]);
  });

  testWidgets('a newer address wins over the one kept on the device', (tester) async {
    final store = InMemoryEntryIntentStore();
    await _Door(tester, store: store).open('/money');
    final again = _Door(tester, store: store);
    await again.open('/plan');
    await again.signIn();
    expect(again.opened, [Uri.parse('/plan')]);
  });

  testWidgets('who asked for no page goes to the business, who has an invitation to where it is taken', (tester) async {
    final door = _Door(tester);
    await door.open('');
    await door.signIn();
    expect(door.opened, [Uri.parse(kHomeAddress)]);

    final joins = _Door(tester);
    await joins.open('');
    await joins.tap(find.byKey(const ValueKey('auth-join')));
    joins.auth.signInAs('user-2');
    await tester.pumpAndSettle();
    expect(joins.opened, [Uri.parse(const EntryIntent.join('x').destination!)]);
  });

  testWidgets('who signs in before the app is there sees that it comes, and then it opens', (tester) async {
    final fetch = Completer<void>();
    final door = _Door(tester)..fetch = () => fetch.future;
    await door.open('/money');
    await door.signIn();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('front-door-loading')), findsOneWidget);
    expect(find.text('Loading this part of DesKilo…'), findsOneWidget);
    expect(find.byType(AuthScreen), findsNothing);
    expect(door.opened, isEmpty);
    fetch.complete();
    await tester.pumpAndSettle();
    expect(door.opened, [Uri.parse('/money')]);
  });

  testWidgets('an app that does not come says so, and Try again opens it at the same page, once', (tester) async {
    final door = _Door(tester)..fetch = () async => throw Exception('no line');
    await door.open('/money');
    expect(find.byType(AuthScreen), findsOneWidget, reason: 'a failed fetch behind the sign-in does not disturb it');
    await door.signIn();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('front-door-failed')), findsOneWidget);
    expect(door.opened, isEmpty);
    door.fetch = () async {};
    await door.tap(find.byKey(const Key('front-door-retry')));
    expect(door.opened, [Uri.parse('/money')]);
  });

  testWidgets('the ways out of the sign-in open the whole app at their page', (tester) async {
    for (final (key, page) in [(const Key('demo-entry'), '/demo'), (const ValueKey('auth-server'), '/server')]) {
      final door = _Door(tester);
      await door.open('');
      await door.tap(find.byKey(key));
      expect(door.opened, [Uri.parse(page)]);
    }
  });

  testWidgets('an address that is not for the sign-in goes to the whole app as it is', (tester) async {
    for (final asked in ['/demo?space=studio&persona=owner&to=/sessions/roster', '/auth?demo=1', '/help?topic=Privacy']) {
      final door = _Door(tester);
      await door.open(asked, signIn: false);
      expect(door.opened, [Uri.parse(asked)]);
      expect(find.byType(AuthScreen), findsNothing);
    }
    final bare = _Door(tester);
    await bare.open('', signIn: false);
    expect(bare.opened, [Uri.parse(kHomeAddress)]);
  });
}
