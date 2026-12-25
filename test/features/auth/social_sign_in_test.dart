// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Social sign-in + account linking (0051): four browser-OAuth providers
// next to e-mail+password — sign-in buttons on the auth screen, and a
// linked-accounts screen to attach/detach them on an existing account.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/auth/domain/social_provider.dart';
import 'package:deskilo/features/auth/presentation/screens/linked_accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../helpers/mock_providers.dart';
import '../../helpers/open_my_account.dart';
import '../../helpers/which_me.dart';

void main() {
  Future<FakeAuthRepository> pumpSignedOut(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(auth: auth), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  testWidgets('the auth screen offers GOOGLE ONLY and a tap starts the '
      'OAuth flow', (tester) async {
    final auth = await pumpSignedOut(tester);

    for (final provider in auth.enabledSocialProviders) {
      expect(
        find.byKey(ValueKey('auth-social-${provider.name}')),
        findsOneWidget,
        reason: '${provider.name} button missing',
      );
    }

    // Retired 2026-07-27: never configured server-side, so every tap
    // ended in a provider error.
    for (final retired in ['microsoft', 'apple', 'facebook']) {
      expect(find.byKey(ValueKey('auth-social-$retired')), findsNothing,
          reason: '$retired must not be offered');
    }

    await tester.tap(find.byKey(const ValueKey('auth-social-google')));
    await tester.pumpAndSettle();
    expect(auth.socialSignIns, [SocialProvider.google]);
  });

  testWidgets('a provider the server has not enabled shows the '
      'unavailable message', (tester) async {
    final auth = await pumpSignedOut(tester);
    auth.socialError = const AuthException('provider is not enabled');

    await tester.tap(find.byKey(const ValueKey('auth-social-google')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Google'), findsWidgets);
    expect(auth.socialSignIns, isEmpty);
  });

  Future<FakeAuthRepository> pumpLinkedAccounts(WidgetTester tester, {bool allProviders = false}) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository.signedIn();
    if (allProviders) auth.enabledSocialProviders = SocialProvider.values;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(auth: auth), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/linked-accounts'));
    await tester.pumpAndSettle();
    return auth;
  }

  testWidgets('linked accounts: the email identity lists, Google offers '
      'Link, linking adds the identity', (tester) async {
    final auth = await pumpLinkedAccounts(tester);

    expect(find.byType(LinkedAccountsScreen), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    for (final provider in auth.enabledSocialProviders) {
      expect(
        find.byKey(ValueKey('link-${provider.name}')),
        findsOneWidget,
      );
    }

    await tester.tap(find.byKey(const ValueKey('link-google')));
    await tester.pumpAndSettle();

    expect(auth.socialLinks, [SocialProvider.google]);
    // The reloaded list now shows Google as linked with an Unlink.
    expect(find.byKey(const ValueKey('unlink-google')), findsOneWidget);
    expect(find.byKey(const ValueKey('link-google')), findsNothing);
  });

  testWidgets('a failed link says WHY, by the server\'s own error code', (
    tester,
  ) async {
    final auth = await pumpLinkedAccounts(tester);
    Future<void> tryLink(AuthException error) async {
      auth.socialError = error;
      await tester.tap(find.byKey(const ValueKey('link-google')));
      await tester.pumpAndSettle();
    }

    await tryLink(const AuthException('x', code: 'manual_linking_disabled'));
    expect(find.textContaining('Allow manual linking'), findsOneWidget);
    expect(find.textContaining('has not enabled it'), findsNothing,
        reason: 'the provider is not what is wrong here');

    await tester.pump(const Duration(seconds: 10));
    await tryLink(const AuthException('x', code: 'provider_disabled'));
    expect(find.textContaining('has not enabled it'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tryLink(const AuthException('x', code: 'identity_already_exists'));
    expect(find.textContaining('already linked to another account'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tryLink(const AuthException('x', code: 'something_new'));
    expect(find.textContaining('something_new'), findsOneWidget,
        reason: 'an unknown failure shows its code so it can be reported');
    expect(auth.socialLinks, isEmpty);
  });

  testWidgets('enabled Apple and Microsoft link to the existing account', (tester) async {
    final auth = await pumpLinkedAccounts(tester, allProviders: true);
    final account = auth.currentUserId;
    for (final provider in [SocialProvider.apple, SocialProvider.microsoft]) {
      final button = find.byKey(ValueKey('link-${provider.name}'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(auth.currentUserId, account);
      expect(auth.socialLinks, contains(provider));
      expect(find.byKey(ValueKey('unlink-${provider.wireName}')), findsOneWidget);
    }
  });

  testWidgets('unlink removes the identity; the last one has no unlink '
      'button', (tester) async {
    final auth = await pumpLinkedAccounts(tester);
    auth.identities = [
      (id: 'ident-email', provider: 'email'),
      (id: 'ident-google', provider: 'google'),
    ];
    // Re-open to load the seeded pair.
    GoRouter.of(tester.element(find.byType(LinkedAccountsScreen))).pop();
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/linked-accounts'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('unlink-google')));
    await tester.pumpAndSettle();

    expect(auth.unlinked.single.provider, 'google');
    // Only the email identity remains → no unlink offered on it.
    expect(find.byKey(const ValueKey('unlink-email')), findsNothing);
  });

  testWidgets('settings opens Linked accounts', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openMyAccount(tester); // #1823: My account is in Me
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('settings-linked-accounts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-linked-accounts')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-linked-accounts')));
    await tester.pumpAndSettle();

    expect(find.byType(LinkedAccountsScreen), findsOneWidget);
  });
}
