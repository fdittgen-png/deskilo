// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's cards, sums, faces and columns (docs/design/ME_DESIGN_LANGUAGE.md §6): an amount is a word, a sign and a number and
// never a colour alone; entries stand beside each other only where each keeps its room; a round face is a person, a square
// one a business in its colour.
import 'package:deskilo/core/ui/me_kit/me_card.dart';
import 'package:deskilo/core/ui/me_kit/me_columns.dart';
import 'package:deskilo/core/ui/me_kit/me_face.dart';
import 'package:deskilo/core/ui/me_kit/me_source_chip.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

void main() {
  testWidgets('a sum is heard as its word and its amount, and a hidden one as hidden', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(
      tester,
      meList(const [
        MeSum(word: 'To pay', sign: Icons.north_east, color: Colors.red, amount: '€120.00'),
        MeSum(word: 'To receive', sign: Icons.south_west, color: Colors.green, amount: '••••', said: 'hidden'),
      ]),
    );
    expect(find.bySemanticsLabel('To pay: €120.00'), findsOneWidget);
    expect(find.bySemanticsLabel('To receive: hidden'), findsOneWidget);
    expect(find.text('To pay'), findsOneWidget, reason: 'the colour does not say it alone');
    expect(find.byIcon(Icons.north_east), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('entries stand beside each other where each keeps its room, else one under the other', (tester) async {
    Future<int> columns({required double width, double textScale = 1}) async {
      await pumpInMe(
        tester,
        width: width,
        textScale: textScale,
        meList([MeColumns(children: [for (var i = 0; i < 5; i++) SizedBox(height: 40, child: Text('entry $i'))])]),
      );
      expect(find.textContaining('entry'), findsNWidgets(5));
      return {for (var i = 0; i < 5; i++) tester.getTopLeft(find.text('entry $i')).dx}.length;
    }

    expect(await columns(width: 390), 1);
    expect(await columns(width: 720), 2);
    expect(await columns(width: 1440), 4);
    expect(await columns(width: 1440, textScale: 2), 2, reason: 'large letters need more room');
  });

  testWidgets('beside each other they are read one after the other, line by line', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(
      tester,
      width: 720,
      meList([
        MeColumns(
          children: [
            for (var i = 0; i < 4; i++)
              Column(children: [Text('name $i'), TextButton(onPressed: () {}, child: Text('act $i'))]),
          ],
        ),
      ]),
    );
    expect(
      tester.semantics.simulatedAccessibilityTraversal().map((node) => node.label).where((label) => label.isNotEmpty),
      [for (var i = 0; i < 4; i++) ...['name $i', 'act $i']],
    );
    semantics.dispose();
  });

  testWidgets('lines to read are no wider than an eye follows, and begin where the page does', (tester) async {
    await pumpInMe(
      tester,
      width: 1440,
      const Scaffold(body: MeReadingColumn(child: SizedBox(key: ValueKey('read'), width: double.infinity, height: 20))),
    );
    final read = tester.getRect(find.byKey(const ValueKey('read')));
    expect(read.left, 0);
    expect(read.width, lessThanOrEqualTo(720));
  });

  testWidgets('chips go on in a second line instead of leaving the page', (tester) async {
    await pumpInMe(
      tester,
      width: 320,
      meList([
        MeChips(children: [for (var i = 0; i < 6; i++) Chip(label: Text('something $i'))]),
      ]),
    );
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 6; i++) {
      expect(tester.getRect(find.text('something $i')).right, lessThanOrEqualTo(320));
    }
  });

  testWidgets('a person is a circle, a business a square in its colour; neither is read out beside the name', (
    tester,
  ) async {
    const hue = Color(0xFF3454D1);
    final semantics = tester.ensureSemantics();
    await pumpInMe(
      tester,
      textScale: 2,
      meList(const [
        Align(child: MeFace.person('Léa Martin')),
        Align(child: MeFace.business('Fabrique Nord', hue: hue)),
      ]),
    );
    BoxDecoration ground(String letters) =>
        tester
                .widget<Container>(find.ancestor(of: find.text(letters), matching: find.byType(Container)).first)
                .decoration!
            as BoxDecoration;
    expect(ground('LM').shape, BoxShape.circle);
    expect((ground('FN').shape, ground('FN').color), (BoxShape.rectangle, hue));
    for (var i = 0; i < 2; i++) {
      expect(tester.getSize(find.byType(MeFace).at(i)), const Size(MeLayout.faceSize, MeLayout.faceSize));
    }
    expect(find.bySemanticsLabel(RegExp('LM|FN')), findsNothing);
    semantics.dispose();
  });
}
