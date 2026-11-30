// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the in-app help is a separate download on the web: opening it shows a progress indicator until the help's
// library is there, then the help; a failed fetch says so in words and offers to try again, and the second try opens
// the help. Only the gate imports the help screen, and only deferred, and only the help screen imports the Markdown
// renderer: a plain import anywhere in lib/ would put both back into the first download.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/features/help/presentation/help_gate.dart';
import 'package:deskilo/features/help/providers/help_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/pump_app.dart';

const _guide =
    '# User Guide\n\n## 1. Getting started\n\nWelcome to the help.\n';

void main() {
  setUpAll(() {
    // markdown_widget wraps blocks in VisibilityDetector, whose batching timer would otherwise survive the test.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  Future<void> pumpGate(WidgetTester tester, Future<void> Function() load) =>
      pumpApp(
        tester,
        const HelpGate(),
        overrides: [
          helpLibraryLoaderProvider.overrideWithValue(load),
          helpContentProvider.overrideWith((ref, languageCode) async => _guide),
        ],
      );

  testWidgets('a progress indicator until the help is there, then the help', (
    tester,
  ) async {
    final fetch = Completer<void>();
    await pumpGate(tester, () async {
      await fetch.future;
      await loadHelpLibrary();
    });
    expect(find.byKey(HelpGate.loadingKey), findsOneWidget);
    expect(find.text('Welcome to the help.'), findsNothing);
    fetch.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(HelpGate.loadingKey), findsNothing);
    expect(find.text('Welcome to the help.'), findsOneWidget);
  });

  testWidgets('a failed fetch says so and the second try opens the help', (
    tester,
  ) async {
    var calls = 0;
    await pumpGate(tester, () async {
      calls++;
      if (calls == 1) throw StateError('offline');
      await loadHelpLibrary();
    });
    await tester.pumpAndSettle();
    expect(find.byKey(HelpGate.failedKey), findsOneWidget);
    expect(
      find.text(
        'The help could not be loaded. Check the connection and try again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(HelpGate.retryKey));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byKey(HelpGate.failedKey), findsNothing);
    expect(find.text('Welcome to the help.'), findsOneWidget);
  });

  test('only the gate imports the help screen, deferred; only the help screen imports the Markdown renderer', () {
    final screenImports = <String>[];
    final markdownImports = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final src = entity.readAsStringSync();
      for (final m in RegExp(
        r'''^(?:import|export)\s+'[^']*help_screen\.dart'([^;]*);''',
        multiLine: true,
      ).allMatches(src)) {
        if (!m.group(1)!.contains('deferred as')) {
          screenImports.add(entity.path);
        }
      }
      if (src.contains("'package:markdown_widget/")) {
        markdownImports.add(entity.path);
      }
    }
    expect(screenImports, isEmpty);
    expect(markdownImports, [
      'lib/features/help/presentation/screens/help_screen.dart',
    ]);
  });
}
