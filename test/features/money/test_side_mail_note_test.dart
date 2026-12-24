// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Before a mail leaves the test side the page says that it goes to whoever sends it: only on the test side, and only
// where the server is new enough to do it.
import 'dart:io';

import 'package:deskilo/features/money/presentation/widgets/test_side_mail_note.dart';
import 'package:deskilo/features/workspace/providers/test_side_mail_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_side.dart';

/// Shows [note] for a business as [overrides] describe it.
Future<void> _show(WidgetTester tester, Widget note, List<Override> overrides, {double width = 800}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: note),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final en = AppLocalizationsEn();
  const note = TestSideMailNote(name: 'Atelier Lumen');

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} the test side names who does not get it', (tester) async {
      await _show(tester, note, onSide('dev', schema: testSideMailsSince), width: width);
      expect(find.text('Test side: this goes to you, not to Atelier Lumen.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('several customers, or one without a name, are not named', (tester) async {
    await _show(tester, const TestSideMailNote.several(), onSide('dev', schema: testSideMailsSince));
    expect(find.text(en.testSideMailsToYou), findsOneWidget);
    await _show(tester, const TestSideMailNote(name: ' '), onSide('dev', schema: testSideMailsSince));
    expect(find.text(en.testSideMailsToYou), findsOneWidget);
  });

  testWidgets('a server that does not do it yet, or has not answered, is not claimed to', (tester) async {
    await _show(tester, note, onSide('dev', schema: testSideMailsSince - 1));
    expect(testSideMailLine, findsNothing);
    await _show(tester, note, onSide('dev'));
    expect(testSideMailLine, findsNothing);
  });

  testWidgets('the live side says nothing: the mail goes to the customer', (tester) async {
    await _show(tester, note, onSide('prod', schema: testSideMailsSince));
    expect(testSideMailLine, findsNothing);
  });

  // The migration may get another number before it is merged; the page must then ask for that one.
  test('the schema asked for is the one that replaces the address', () {
    final file = Directory('supabase/migrations')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .singleWhere((name) => name.endsWith('_nothing_leaves_the_test_side.sql'));
    expect(testSideMailsSince, int.parse(file.split('_').first));
  });
}
