// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — two design languages, one app. A space wears its brand colour
// and, when it is a development space, the #917 strip; Me wears
// DesKilo's ink-blue and neither — also on the pages pushed from it. In
// the space, the title names it, and the avatar goes back to
// Me; entering a space is a visible curtain unless motion is off.
import 'package:deskilo/app/shell/shell_screen.dart';
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/me/presentation/me_shell.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

const _brand = 0xFFB0413E;

FakeWorkspaceRepository _brandedDevSpace() {
  final repo = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {'workspaceBranding': true},
  );
  repo.workspaces[0] = repo.workspaces[0].copyWith(
    branding: {'seed_color': '#B0413E'},
    environment: 'dev',
  );
  return repo;
}

Color _primaryAt(WidgetTester tester, Finder finder) =>
    Theme.of(tester.element(finder)).colorScheme.primary;

void main() {
  testWidgets('a space shows its brand and its strip; Me shows neither, '
      'on its own screens and on the pages pushed from it', (tester) async {
    final router = await pumpMeApp(tester, workspace: _brandedDevSpace(), extraOverrides: [oldMe()]);
    final brand = DeskiloTheme.light(brand: const Color(_brand)).colorScheme.primary;
    final ink = DeskiloTheme.light(brand: DeskiloTheme.meLayerSeed).colorScheme.primary;
    expect(brand, isNot(ink));

    expect(router.state.uri.path, '/reserve');
    expect(find.byKey(const ValueKey('development-banner')), findsOneWidget);
    expect(_primaryAt(tester, find.byType(ShellScreen)), brand);

    await tester.tap(find.byKey(const ValueKey('shell-back-to-me')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/me');
    expect(find.byKey(const ValueKey('development-banner')), findsNothing);
    expect(_primaryAt(tester, find.byType(MeShell)), ink);

    await pushTo(tester, router, '/linked-accounts');
    expect(find.byKey(const ValueKey('development-banner')), findsNothing);
    expect(_primaryAt(tester, find.byType(Scaffold).last), ink);

    await goTo(tester, router, '/reserve');
    expect(find.byKey(const ValueKey('development-banner')), findsOneWidget);
    expect(_primaryAt(tester, find.byType(ShellScreen)), brand);
  });

  testWidgets('what a page of Me opens as it arrives from a space wears Me too', (tester) async {
    const place = PublicWorkspace('demo-quai', 'https://demo.invalid', 'key', {
      'name': 'Le Quai Numérique',
      'host_type': 'company',
      'kinds': ['coworking'],
    });
    final router = await pumpMeApp(
      tester,
      workspace: _brandedDevSpace(),
      directory: FakeDirectoryRepository()..cards.add(place),
      size: const Size(1440, 900),
      extraOverrides: [oldMe(), personalShellEnabledProvider.overrideWithValue(true)],
    );
    final space = find.byType(ShellScreen);
    expect(Theme.of(tester.element(space)).extension<MeTokens>(), isNull);

    await goTo(tester, router, '/me/discover?peek=place:${place.source}/${place.id}');
    final peek = Theme.of(tester.element(find.byKey(const ValueKey('me-peek'))));
    expect(peek.extension<MeTokens>(), isNotNull);
    expect(peek.colorScheme.primary, MeTokens.light.accent);
    expect(tester.takeException(), isNull);
  });

  testWidgets('workspace identity does not switch spaces; Me is the entry point', (tester) async {
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [oldMe()]);
    expect(find.descendant(
        of: find.byKey(const ValueKey('space-chip')),
        matching: find.text('DesKilo · Test Space')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('space-chip')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('space-switcher-ws-1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-back-to-me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-space-ws-2')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(ShellScreen)));
    expect(container.read(currentWorkspaceProvider).value?.id, 'ws-2');
    expect(find.descendant(
        of: find.byKey(const ValueKey('space-chip')),
        matching: find.text('DesKilo · Second Space')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('space-chip')), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-back-to-me')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/me');
  });

  testWidgets('entering a space from Me is a visible curtain, then the space',
      (tester) async {
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [oldMe()]);
    await goTo(tester, router, '/me');
    await tester.tap(find.byKey(const ValueKey('me-space-ws-2')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const ValueKey('space-entry-curtain')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('space-entry-curtain')), findsNothing);
    expect(router.state.uri.path, '/reserve');
    final container = ProviderScope.containerOf(tester.element(find.byType(ShellScreen)));
    expect(container.read(currentWorkspaceProvider).value?.id, 'ws-2');
  });

  testWidgets('with reduced motion there is no curtain: the space opens',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [oldMe()]);
    await goTo(tester, router, '/me');
    await tester.tap(find.byKey(const ValueKey('me-space-ws-2')));
    await tester.pump();
    expect(find.byKey(const ValueKey('space-entry-curtain')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('space-entry-curtain')), findsNothing);
    expect(router.state.uri.path, '/reserve');
  });
}
