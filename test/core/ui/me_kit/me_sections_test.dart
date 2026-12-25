// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page of settings in Me: each part under its heading, its lines on the page and not in a card, in the width that reads
// well. The same page in a business keeps its cards.
import 'package:deskilo/core/ui/kit/sectioned_page.dart';
import 'package:deskilo/core/ui/me_kit/me_sections.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

final _page = Scaffold(
  body: SectionedPage(
    id: 'page',
    header: const [Text('Only you see this')],
    sections: [
      PageSection(
        id: 'look',
        title: 'Look',
        description: 'How the app shows itself',
        help: const Icon(Icons.help_outline, key: ValueKey('look-help')),
        action: TextButton(key: const ValueKey('look-act'), onPressed: () {}, child: const Text('Reset')),
        children: const [ListTile(title: Text('Theme'))],
      ),
      const PageSection(id: 'name', title: 'Name', padded: true, children: [Text('Shown to others')]),
    ],
  ),
);

void main() {
  testWidgets('a part stands under its heading, with what it is for, and no card is drawn around its lines', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpInMe(tester, _page);

    final heading = find.text('Look'), about = find.text('How the app shows itself'), line = find.text('Theme');
    expect(tester.getSemantics(heading), isSemantics(label: 'Look', isHeader: true));
    expect(rectOf(tester, heading).bottom, lessThan(rectOf(tester, about).top));
    expect(rectOf(tester, about).bottom, lessThan(rectOf(tester, line).top));
    expect(rectOf(tester, find.text('Only you see this')).bottom, lessThan(rectOf(tester, heading).top));

    // Words of a part without rows of its own begin where its heading begins.
    expect(rectOf(tester, find.text('Shown to others')).left, rectOf(tester, find.text('Name')).left);
    expect(find.descendant(of: find.byType(MeSections), matching: find.byType(DecoratedBox)), findsNothing);
    handle.dispose();
  });

  testWidgets('what helps with a part and its act stand at the end of the heading\'s line, also beside large words', (
    tester,
  ) async {
    for (final scale in [1.0, 1.3]) {
      await pumpInMe(tester, _page, textScale: scale);
      final heading = rectOf(tester, find.text('Look'));
      for (final key in ['look-help', 'look-act']) {
        final it = rectOf(tester, find.byKey(ValueKey(key)));
        expect(it.center.dy, moreOrLessEquals(heading.center.dy, epsilon: 1), reason: '$key at $scale');
        expect(it.left, greaterThan(heading.left), reason: '$key at $scale');
        expect(it.right, lessThanOrEqualTo(390 - MeSpace.s4), reason: '$key at $scale');
      }
    }
  });

  testWidgets('on a wide window the lines keep the width that reads well; a business keeps its cards', (tester) async {
    await pumpInMe(tester, _page, width: 1440);
    final card = find.byKey(const ValueKey('page-card-look'));
    expect(rectOf(tester, card).width, lessThan(800));

    await pumpInMe(tester, _page, width: 1440, inMe: false);
    expect(find.byType(MeSections), findsNothing);
    expect(card, findsOneWidget);
  });
}
