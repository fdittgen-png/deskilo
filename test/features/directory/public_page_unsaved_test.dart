// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5148 — the public page editor asks before it is left with an edit not yet
// saved, and only then: "Keep editing" keeps the entry, "Discard changes"
// leaves, an unchanged page and a saved one leave without a question, and
// leaving through the router asks as Back does.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _dialog = ValueKey('unsaved-changes-dialog');
const _description = ValueKey('public-page-editor-text-field-description');
const _save = ValueKey('public-page-editor-portal-save-preview');

Future<FakeDirectoryRepository> _open(WidgetTester tester) async {
  final directory = FakeDirectoryRepository();
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        directory: directory,
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/settings/public-page'));
  await tester.pumpAndSettle();
  return directory;
}

Future<void> _back(WidgetTester tester) async {
  unawaited(Navigator.of(tester.element(find.byKey(_save))).maybePop());
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.byKey(_description));
  await tester.enterText(find.byKey(_description), text);
  await tester.pump();
}

/// A tap, and the page settled after it.
Future<void> _tapped(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('unchanged, the page leaves without a question', (tester) async {
    await _open(tester);
    expect(find.byKey(_save), findsOneWidget);
    await _back(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('edited, Back asks; Keep editing keeps the entry, Discard leaves', (tester) async {
    await _open(tester);
    await _type(tester, 'Our new words');
    await _back(tester);
    expect(find.byKey(_dialog), findsOneWidget);
    await _tapped(tester, find.byKey(const ValueKey('unsaved-changes-keep')));
    expect(find.text('Our new words'), findsOneWidget);
    await _back(tester);
    await _tapped(tester, find.byKey(const ValueKey('unsaved-changes-discard')));
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('the published switch alone is an edit too', (tester) async {
    await _open(tester);
    await _tapped(tester, find.byKey(const ValueKey('public-page-editor-portal-published')));
    await _back(tester);
    expect(find.byKey(_dialog), findsOneWidget);
  });

  testWidgets('leaving through the router asks as Back does', (tester) async {
    await _open(tester);
    await _type(tester, 'Our new words');
    GoRouter.of(tester.element(find.byKey(_save))).go('/settings');
      await tester.pumpAndSettle();
    expect(find.byKey(_dialog), findsOneWidget);
    await _tapped(tester, find.byKey(const ValueKey('unsaved-changes-keep')));
    expect(find.text('Our new words'), findsOneWidget);
  });

  testWidgets('saved, the page is clean again', (tester) async {
    final directory = await _open(tester);
    await _type(tester, 'Our new words');
    await tester.ensureVisible(find.byKey(_save));
    await _tapped(tester, find.byKey(_save));
    expect((directory.pages['ws-1']!['document'] as Map)['description'], 'Our new words');
    // The routed preview of the saved page, then back on the editor.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _back(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(find.byKey(_save), findsNothing);
  });
}
