// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the guide is searched where it is read. Typing lists the headings
// that match and the lines of text that do, each with its heading; Enter
// moves the guide to the next match; nothing matching says so. In English
// and in French (accents folded). The Contents drawer groups the headings
// by chapter, folded, the chapter being read open.
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/features/help/presentation/screens/help_screen.dart';
import 'package:deskilo/features/help/providers/help_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/pump_app.dart';
import 'guide_fixtures.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Future<void> _pump(
  WidgetTester tester, {
  required String guide,
  required Map<String, String> anchors,
  Locale locale = const Locale('en'),
}) async {
  await pumpApp(
    tester,
    const HelpScreen(),
    locale: locale,
    size: const Size(800, 1000),
    overrides: [
      helpContentProvider.overrideWith((ref, languageCode) async => guide),
      helpAnchorsProvider.overrideWith((ref, languageCode) async => anchors),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_k('help-search-field'), text);
  await tester.pump(AppDurations.searchDebounce);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

/// Every text inside [finder].
String _said(WidgetTester tester, Finder finder) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(
      of: finder,
      matching: find.byType(Text),
      matchRoot: true,
    ),
  ))
    t.data ?? '',
].join('\n');

/// How far the guide has scrolled.
double _scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(MarkdownWidget),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

void main() {
  setUpAll(() {
    // markdown_widget wraps blocks in VisibilityDetector (the contents
    // follow it), whose batching timer would otherwise survive the test.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  testWidgets('English: a heading matches; Enter moves the guide to it', (
    tester,
  ) async {
    await _pump(tester, guide: guideEn, anchors: anchorsEn);
    expect(_k('help-search-field'), findsOneWidget);
    expect(_scrolled(tester), 0);

    await _type(tester, 'credit');
    final first = _said(tester, _k('help-search-match-0'));
    expect(first, contains('Credit notes'));
    expect(first, contains('Money'), reason: 'the chapter it is in');
    expect(_said(tester, _k('help-search-position')), '0 of 1');

    await _enter(tester);
    expect(_said(tester, _k('help-search-position')), '1 of 1');
    expect(_scrolled(tester), greaterThan(0));

    await tester.tap(_k('help-search-clear'));
    await tester.pumpAndSettle();
    expect(_k('help-search-matches'), findsNothing);
  });

  testWidgets('English: a word only the text holds is shown with its '
      'heading; nothing matching says so', (tester) async {
    await _pump(tester, guide: guideEn, anchors: anchorsEn);

    await _type(tester, 'Quorum');
    final said = _said(tester, _k('help-search-match-0'));
    expect(said, contains('A request needs a quorum of validators.'));
    expect(said, contains('Decisions'));
    expect(_k('help-search-match-1'), findsNothing);

    await _type(tester, 'invoice register');
    expect(_k('help-search-nothing'), findsOneWidget);
    expect(
      _said(tester, _k('help-search-nothing')),
      contains('invoice register'),
    );
    expect(_k('help-search-match-0'), findsNothing);
  });

  testWidgets('French: accents folded for a heading and for the text; '
      'nothing matching says so', (tester) async {
    await _pump(
      tester,
      guide: guideFr,
      anchors: anchorsFr,
      locale: const Locale('fr'),
    );

    await _type(tester, 'echeance');
    expect(_said(tester, _k('help-search-match-0')), contains('Échéance'));
    await _enter(tester);
    expect(_scrolled(tester), greaterThan(0));

    await _type(tester, 'regle');
    final said = _said(tester, _k('help-search-match-0'));
    expect(said, contains('Un avoir est réglé par remboursement.'));
    expect(said, contains('Avoirs'));

    await _type(tester, 'quorum');
    expect(_said(tester, _k('help-search-nothing')), contains('quorum'));
    expect(_said(tester, _k('help-search-nothing')), contains('guide'));
  });

  testWidgets('Contents: chapters folded, the chapter being read open', (
    tester,
  ) async {
    await _pump(tester, guide: guideEn, anchors: anchorsEn);
    await _type(tester, 'Decisions');
    await _enter(tester);

    await tester.tap(_k('help-toc-button'));
    await tester.pumpAndSettle();
    // Money is being read: open, its sections listed.
    expect(_k('help-contents-chapter-4'), findsOneWidget);
    expect(_k('help-contents-section-6'), findsOneWidget);
    // Getting started is folded: its section is not listed.
    expect(_k('help-contents-chapter-2'), findsOneWidget);
    expect(_k('help-contents-section-3'), findsNothing);

    await tester.tap(_k('help-contents-chapter-2'));
    await tester.pumpAndSettle();
    await tester.tap(_k('help-contents-section-3'));
    await tester.pumpAndSettle();
    expect(_k('help-contents'), findsNothing, reason: 'the drawer closed');
  });
}
