// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The heading of a group of places: a tap folds it and says so, what stands beside its words stands on their line and does
// its own act, and only a group of my own can be renamed or removed.
import 'package:deskilo/features/me/presentation/me_spaces_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/ui/me_kit/me_host.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late List<String> done;
  setUp(() => done = []);

  Future<void> pump(WidgetTester tester, {double width = 1440, double textScale = 1, bool own = true}) => pumpInMe(
    tester,
    width: width,
    textScale: textScale,
    meList([
      MeGroupHeader(
        id: 'g',
        title: 'Atelier du Marché',
        count: 2,
        folded: false,
        own: own,
        onToggle: () => done.add('fold'),
        onRename: () => done.add('rename'),
        onDelete: () => done.add('delete'),
        onOverview: () => done.add('overview'),
      ),
    ]),
  );

  for (final width in [390.0, 1440.0]) {
    testWidgets('what stands beside the words stands on their line at ${width.round()}', (tester) async {
      await pump(tester, width: width);
      final line = tester.getCenter(find.text('Atelier du Marché')).dy;
      for (final beside in [_key('me-group-count-g'), find.byIcon(Icons.expand_more_rounded), find.byIcon(Icons.more_horiz_rounded)]) {
        expect(tester.getCenter(beside).dy, moreOrLessEquals(line, epsilon: 3), reason: '$beside');
      }
      final overview = find.descendant(of: _key('me-group-overview-g'), matching: find.byType(Text));
      expect(tester.getCenter(overview).dy, moreOrLessEquals(line, epsilon: 3));
    });
  }

  testWidgets('a tap on the words folds the group, and the overview and the menu do their own act', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(tester.getSemantics(_key('me-group-g')), matchesSemantics(
      label: 'Atelier du Marché\n2',
      isButton: true,
      isHeader: true,
      hasTapAction: true,
      hasFocusAction: true,
      isFocusable: true,
      hasExpandedState: true,
      isExpanded: true,
    ));
    await tester.tap(_key('me-group-g'));
    await tester.tap(_key('me-group-overview-g'));
    expect(done, ['fold', 'overview']);
    for (final act in ['rename', 'delete']) {
      await tester.tap(_key('me-group-menu-g'));
      await tester.pumpAndSettle();
      await tester.tap(_key('me-group-$act-g'));
      await tester.pumpAndSettle();
    }
    expect(done.skip(2), ['rename', 'delete']);
    semantics.dispose();
  });

  testWidgets('a group that is not my own has no menu', (tester) async {
    await pump(tester, own: false);
    expect(_key('me-group-menu-g'), findsNothing);
  });

  testWidgets('large letters on a narrow phone cut nothing and leave every act', (tester) async {
    await pump(tester, width: 320, textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(_key('me-group-overview-g'));
    expect(done, ['overview']);
  });
}
