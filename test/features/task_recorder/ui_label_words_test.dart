// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the recorder's table of the app's words is a separate download on the web: a recorder page shows the loading
// view until the table is there, then the page; a failed fetch shows the read-failure banner, and Try again opens the
// page. Only ui_label_words.dart imports the generated table, and only deferred: a plain import anywhere in lib/ would
// put it back into the first download.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/task_recorder/presentation/ui_label_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _page = Text('the recorder page');

void main() {
  Future<void> pumpGate(WidgetTester tester, Future<void> Function() load) =>
      pumpApp(
        tester,
        const RecorderLabelsGate(child: _page),
        overrides: [uiLabelsLoaderProvider.overrideWithValue(load)],
      );

  testWidgets('the loading view until the table is there, then the page', (
    tester,
  ) async {
    final fetch = Completer<void>();
    await pumpGate(tester, () async {
      await fetch.future;
      await loadUiLabels();
    });
    expect(find.byKey(RecorderLabelsGate.loadingKey), findsOneWidget);
    expect(find.text('the recorder page'), findsNothing);
    fetch.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(RecorderLabelsGate.loadingKey), findsNothing);
    expect(find.text('the recorder page'), findsOneWidget);
  });

  testWidgets('a failed fetch shows the banner and Try again opens the page', (
    tester,
  ) async {
    var calls = 0;
    await pumpGate(tester, () async {
      calls++;
      if (calls == 1) throw StateError('offline');
      await loadUiLabels();
    });
    await tester.pumpAndSettle();
    expect(find.byKey(RecorderLabelsGate.failedKey), findsOneWidget);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
    await tester.tap(find.byKey(RecorderLabelsGate.retryKey));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byKey(RecorderLabelsGate.failedKey), findsNothing);
    expect(find.text('the recorder page'), findsOneWidget);
  });

  test('once the table is there, a message key reads in the app\'s words', () {
    expect(uiLabelsLoaded, isTrue);
    final l = AppLocalizationsEn();
    expect(uiLabel(l, 'commonRetry'), l.commonRetry);
    expect(uiLabel(l, 'no-such-message'), isNull);
  });

  test('only ui_label_words.dart imports the table, and only deferred', () {
    final plain = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final line in f.readAsLinesSync()) {
        if (!line.startsWith('import ') || !line.contains('ui_labels.g.dart')) {
          continue;
        }
        final ok =
            f.path.endsWith('ui_label_words.dart') &&
            line.contains(' deferred as ');
        if (!ok) plain.add('${f.path}: $line');
      }
    }
    expect(plain, isEmpty);
  });
}
