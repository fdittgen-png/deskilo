// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S7 -- Me › Discover: Le Quai Numérique opens in Me's peek (a panel beside the list at 1440, a tall sheet at
// 390), the list stays where it was, Esc closes the panel, and Write to the hosts opens the inquiry sheet from the
// peek. Classes are Discover's main button, and their directory opens in the same peek (#4921 S9). Every fake is set
// here. A link to a place opens it in a fresh app, read from its source; one no longer listed says so (#4992).
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/public_workspace_view.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/providers/class_directory_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _origin = 'https://demo.invalid';
const _quai = PublicWorkspace('demo-quai', _origin, 'key', {
  'name': 'Le Quai Numérique',
  'address': '9 quai des Pêcheurs\n34200 Sète',
  'host_type': 'company',
  'kinds': ['coworking'],
});

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

Finder get _view => _key('directory-view-${_quai.source}/${_quai.id}');

Future<void> _discover(WidgetTester tester, Size size) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    directory: FakeDirectoryRepository()..cards.add(_quai),
    size: size,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/discover');
  await tester.ensureVisible(_view);
  await tester.pumpAndSettle();
  await tester.tap(_view);
  await tester.pumpAndSettle();
}

/// A directory with no class yet: what the peek holds is the directory, not its classes.
class _NoClasses implements ClassDirectory {
  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => const ClassFeed();

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {}

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {}

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) => throw UnimplementedError('the peek never buys a class');

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product, {required String requestId, PersonalInfo? buyer, bool monthly = false}) =>
      throw UnimplementedError('the peek never buys a class');

  @override
  Future<ClassPurchase> release(String workspace, String purchase) => throw UnimplementedError('the peek never buys a class');
}

Finder _inPeek(Finder finder) =>
    find.descendant(of: _key('me-peek'), matching: finder);

void main() {
  for (final (name, size, panel) in [
    ('a desk (1440)', _desk, true),
    ('a phone (390)', _phone, false),
  ]) {
    testWidgets(
      'on $name, Le Quai Numérique opens in the peek and the inquiry sheet opens from it',
      (tester) async {
        await _discover(tester, size);
        expect(_key('me-peek'), findsOneWidget);
        expect(_inPeek(find.text('Le Quai Numérique')), findsWidgets);
        expect(
          _view,
          findsOneWidget,
          reason: 'Discover stays under the peek, not replaced by a page',
        );
        if (panel) {
          final page = tester.getRect(_inPeek(find.byType(PublicWorkspaceView)));
          expect(page.width, MeLayout.peekWidth);
          expect(
            page.right,
            size.width - MeLayout.dockInset,
            reason: 'the panel stands at the end edge',
          );
        }
        final write = _inPeek(_key('write-to-hosts'));
        await tester.ensureVisible(write);
        await tester.pumpAndSettle();
        await tester.tap(write);
        await tester.pumpAndSettle();
        expect(_key('inquiry-sheet'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Esc closes the peek and leaves Discover as it was', (
    tester,
  ) async {
    await _discover(tester, _desk);
    expect(_key('me-peek'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_key('me-peek'), findsNothing);
    expect(_view, findsOneWidget);
  });

  for (final (name, size) in [('a desk (1440)', _desk), ('a phone (390)', _phone)]) {
    testWidgets('on $name, Classes opens the class directory in the peek', (tester) async {
      final router = await pumpMeApp(
        tester,
        workspace: FakeWorkspaceRepository(workspaces: []),
        directory: FakeDirectoryRepository()..cards.add(_quai),
        size: size,
        extraOverrides: [
          personalShellEnabledProvider.overrideWithValue(true),
          classDirectoryProvider.overrideWith((ref, _) => _NoClasses()),
        ],
      );
      await goTo(tester, router, '/me/discover');
      await tester.tap(_key('me-discover-classes'));
      await tester.pumpAndSettle();
      expect(_inPeek(_key('session-booking-none')), findsOneWidget);
    });
  }

  group('#4992 a link to a place, opened in a fresh app', () {
    Future<void> open(WidgetTester tester, String id) async {
      final router = await pumpMeApp(
        tester,
        workspace: FakeWorkspaceRepository(workspaces: []),
        directory: FakeDirectoryRepository()..cards.add(_quai),
        size: _desk,
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
      );
      await goTo(tester, router, '/me/discover?peek=place:$_origin/$id');
      await tester.pumpAndSettle();
    }

    testWidgets('opens the place in the peek, read from its source', (
      tester,
    ) async {
      await open(tester, _quai.id);
      expect(_key('me-peek'), findsOneWidget);
      expect(_inPeek(find.text('Le Quai Numérique')), findsWidgets);
      expect(_inPeek(_key('me-peek-place-gone')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a place its source no longer lists says so, never an '
        'empty card', (tester) async {
      await open(tester, 'demo-gone');
      expect(_key('me-peek'), findsOneWidget);
      expect(_inPeek(_key('me-peek-place-gone')), findsOneWidget);
      expect(
        _inPeek(find.text('This place is no longer published.')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
