// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of profiles says which business is a test. One that is real stands without a mark while it is alone; a pair
// names both of its sides, Test and Real. Held on a phone, on a desk and in German with larger text.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

/// Opens the list of profiles with [change] applied to the one business there is, in a window [width] wide and in
/// [language] with the text [scale] times as large.
Future<void> _profiles(
  WidgetTester tester,
  List<Workspace> Function(Workspace) change, {
  required double width,
  String language = 'en',
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.localesTestValue = [Locale(language)];
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final all = change(workspace.workspaces.first);
  workspace.workspaces
    ..clear()
    ..addAll(all);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(workspace: workspace), oldMe()],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/profiles'));
  await tester.pumpAndSettle();
}

/// The words of the two sides in the language under test.
typedef _Words = ({String test, String real});

void main() {
  const english = (test: 'Test — for trying things out', real: 'Real — the invoices are owed');
  const german = (test: 'Test — zum Ausprobieren', real: 'Echt — die Rechnungen sind geschuldet');
  for (final (double width, String language, double scale, _Words words) in [
    (390, 'en', 1, english),
    (1366, 'en', 1, english),
    (390, 'de', 1.3, german),
  ]) {
    final at = '${width.toInt()} wide, $language, text times $scale';

    testWidgets('a real business alone has no mark ($at)', (tester) async {
      await _profiles(tester, (w) => [w.copyWith(environment: 'prod')], width: width, language: language, scale: scale);
      final card = find.byKey(const ValueKey('profiles-environment-dev-ws-1'));
      expect(card, findsOneWidget);
      expect(find.text(words.real), findsNothing);
      expect(find.text(words.test), findsNothing);
      expect(find.descendant(of: card, matching: find.byTooltip(words.real)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a test business alone says Test, to a screen reader too ($at)', (tester) async {
      await _profiles(tester, (w) => [w.copyWith(environment: 'dev')], width: width, language: language, scale: scale);
      expect(find.text(words.test), findsOneWidget);
      expect(find.byTooltip(words.test), findsOneWidget);
      expect(find.text(words.real), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a pair says Test and Real where its sides stand together ($at)', (tester) async {
      await _profiles(
        tester,
        (w) => [
          w.copyWith(pairId: 'pair-1', environment: 'dev'),
          w.copyWith(id: 'ws-prod', pairId: 'pair-1', environment: 'prod'),
        ],
        width: width,
        language: language,
        scale: scale,
      );
      final test = find.byKey(const ValueKey('profile-pair-dev-pair-1'));
      final real = find.byKey(const ValueKey('profile-pair-prod-pair-1'));
      expect(find.descendant(of: test, matching: find.text(words.test)), findsOneWidget);
      expect(find.descendant(of: real, matching: find.text(words.real)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
