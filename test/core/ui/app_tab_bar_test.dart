// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app's tab bar on a phone, with the fonts of the app: two or three tabs share the width, a label takes a second line
// between its words and never inside one, and a row whose words need more than the width scrolls sideways.
import 'package:deskilo/core/ui/app_tab_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ux/experience_guards.dart' show loadRealFonts;

/// Pumps a bar with [labels] on a phone 390 px wide, for a reader whose text is [scale] times as large.
Future<void> pumpTabs(WidgetTester tester, List<String> labels, {double scale = 1}) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(fontFamily: 'Roboto'),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: DefaultTabController(
          length: labels.length,
          child: Scaffold(body: AppTabBar(tabs: [for (final l in labels) AppTab(l)])),
        ),
      ),
    ),
  ));
}

/// How many lines [label] stands on.
int linesOf(WidgetTester tester, String label) {
  final text = tester.renderObject<RenderParagraph>(find.text(label));
  final tops = {
    for (var i = 0; i < label.length; i++)
      text.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dy,
  };
  return tops.length;
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('a word that is almost as wide as its tab stays whole', (tester) async {
    await pumpTabs(tester, ['Mon calendrier', 'Emplacements', 'Alertes']);
    expect(linesOf(tester, 'Emplacements'), 1);
    expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isFalse, reason: 'all three tabs stay in view');
  });

  testWidgets('a long label of a fixed tab takes a second line between its words', (tester) async {
    await pumpTabs(tester, ['A label of several words', 'Second', 'Third']);
    expect(linesOf(tester, 'A label of several words'), 2);
    expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isFalse);
  });

  testWidgets('words that need more than the width scroll sideways, whole', (tester) async {
    await pumpTabs(tester, ['Mon calendrier', 'Emplacements', 'Alertes'], scale: 2);
    expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isTrue);
    for (final label in ['Mon calendrier', 'Emplacements', 'Alertes']) {
      expect(linesOf(tester, label), 1, reason: label);
    }
    expect(tester.takeException(), isNull);
  });
}
