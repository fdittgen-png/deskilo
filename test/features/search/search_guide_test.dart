// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the app's search finds the guide: a section whose heading or
// text holds the words, under its own kind ("Guide") and its chapter,
// listed after the pages; nothing in the guide adds nothing. Choosing one
// opens the help at that section through the help's own address, the
// second of two equal headings by its own anchor.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/search_guide_source.dart';
import 'package:deskilo/features/help/domain/guide_index.dart';
import 'package:deskilo/features/help/presentation/screens/help_screen.dart';
import 'package:deskilo/features/help/providers/help_providers.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/mock_providers.dart';
import '../help/guide_fixtures.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Future<GoRouter> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          guide: GuideIndex.parse(guideEn, anchors: anchorsEn),
        ),
        helpContentProvider.overrideWith((ref, languageCode) async => guideEn),
        helpAnchorsProvider.overrideWith(
          (ref, languageCode) async => anchorsEn,
        ),
        searchScopeProvider.overrideWithValue(
          (account: 'u1', server: 'https://dev', workspace: 'ws-1'),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final c = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  final router = c.read(routerProvider)..go('/invoices');
  await tester.pumpAndSettle();
  return router;
}

Future<void> _search(WidgetTester tester, String text) async {
  if (_k('search-palette').evaluate().isEmpty) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

/// The ids of the results shown, in order.
List<String> _shown(WidgetTester tester) => [
  for (final e in find
      .byWidgetPredicate(
        (w) =>
            w is ListTile &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('search-result-'),
      )
      .evaluate())
    (e.widget.key! as ValueKey<String>).value.substring('search-result-'.length),
];

String _said(WidgetTester tester, String id) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: _k('search-result-$id'), matching: find.byType(Text)),
  ))
    t.data ?? '',
].join('\n');

void main() {
  setUpAll(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  testWidgets('a heading and a word only the text holds are found under '
      '"Guide" and their chapter; nothing matching adds nothing', (
    tester,
  ) async {
    await _pump(tester);
    await _search(tester, 'credit notes');
    expect(_said(tester, 'guide:en:5'), 'Credit notes\nGuide · Money');

    await _search(tester, 'quorum');
    expect(_shown(tester), ['guide:en:6']);
    expect(_said(tester, 'guide:en:6'), 'Decisions\nGuide · Money');

    await _search(tester, 'zzz nothing here');
    expect(_shown(tester), isEmpty);
    expect(_k('search-nothing'), findsOneWidget);
  });

  testWidgets('the guide is listed after the pages', (tester) async {
    await _pump(tester);
    // "Invoice" names pages and the guide's Money text.
    await _search(tester, 'invoice');
    final shown = _shown(tester);
    final guide = shown.indexWhere((id) => id.startsWith('guide:'));
    expect(guide, greaterThan(0), reason: '$shown');
    expect(
      shown.skip(guide).every((id) => id.startsWith('guide:')),
      isTrue,
      reason: '$shown',
    );
  });

  testWidgets('choosing a section opens the help at it', (tester) async {
    final router = await _pump(tester);
    await _search(tester, 'how to use this guide');
    expect(_said(tester, 'guide:en:8'), contains('Guide · How to use'));
    await tester.tap(_k('search-result-guide:en:8'));
    await tester.pumpAndSettle();
    final uri = router.routeInformationProvider.value.uri;
    expect(uri.path, '/help');
    expect(uri.queryParameters['anchor'], 'setup.guide.how-to-read');
    expect(find.byType(HelpScreen), findsOneWidget);
  });

  test('the address names the anchor and the heading', () {
    final index = GuideIndex.parse(guideEn, anchors: anchorsEn);
    expect(
      guideRoute(index.sections[5]),
      '/help?anchor=user.money.credit-notes&topic=Credit+notes',
    );
    expect(guideRoute(index.sections[0]), '/help?topic=User+Guide');
  });
}
