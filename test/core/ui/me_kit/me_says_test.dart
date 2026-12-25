// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me says on a page (docs/design/ME_DESIGN_LANGUAGE.md §7.4): the heading of a day, what could not be read, that there
// is nothing here. Each is heard as what it is, and what can be done about it is on a button beside it.
import 'package:deskilo/core/ui/me_kit/me_says.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

void main() {
  testWidgets('a heading is one for a screen reader, and today\'s wears the accent', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, meList(const [MeHeading('Today', now: true), MeHeading('Tomorrow')]));
    for (final day in ['Today', 'Tomorrow']) {
      expect(tester.getSemantics(find.text(day)), isSemantics(label: day, isHeader: true));
    }
    Color? color(String day) => DefaultTextStyle.of(tester.element(find.text(day))).style.color;
    expect(color('Today'), MeTokens.light.accent);
    expect(color('Tomorrow'), MeTokens.light.secondaryText);
    semantics.dispose();
  });

  testWidgets('what stands at the end of a heading goes under its words where both have no room', (tester) async {
    final heading = meList([
      MeHeading('Atelier du Marché', end: TextButton(onPressed: () {}, child: const Text('All my places'))),
    ]);
    final words = find.text('Atelier du Marché'), end = find.byType(TextButton);
    await pumpInMe(tester, heading);
    expect(tester.getCenter(end).dy, closeTo(tester.getCenter(words).dy, 1));
    expect(tester.getRect(end).right, 390 - MeSpace.s4);
    await pumpInMe(tester, heading, width: 320, textScale: 2);
    expect(tester.getRect(end).top, greaterThanOrEqualTo(tester.getRect(words).bottom));
    expect(tester.getRect(end).right, lessThanOrEqualTo(320 - MeSpace.s4));
  });

  testWidgets('the sign that folds a list stands beside its heading, however long that is', (tester) async {
    const long = 'A business whose name is much longer than one line of a phone has room for';
    await pumpInMe(tester, meList(const [MeFold(long, child: Text('its people'))]));
    final words = tester.getRect(find.text(long)), sign = tester.getRect(find.byIcon(Icons.expand_less_rounded));
    expect(sign.left, greaterThanOrEqualTo(words.right));
    expect(sign.center.dy, closeTo(words.center.dy, 1));
    expect(sign.right, 390 - MeSpace.s4);
  });

  testWidgets('a list under a heading is put away and brought back, and says which it is', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, meList(const [MeFold('Atelier du Marché', child: Text('its people'))]));
    expect(find.text('its people'), findsOneWidget);
    expect(tester.getSemantics(find.text('Atelier du Marché')), isSemantics(isButton: true, isExpanded: true));
    await tester.tap(find.text('Atelier du Marché'));
    await tester.pumpAndSettle();
    expect(find.text('its people'), findsNothing);
    expect(tester.getSemantics(find.text('Atelier du Marché')), isSemantics(isButton: true, isExpanded: false));
    await tester.tap(find.text('Atelier du Marché'));
    await tester.pumpAndSettle();
    expect(find.text('its people'), findsOneWidget);
    semantics.dispose();
  });

  for (final width in const [320.0, 390.0, 1440.0]) {
    testWidgets('at $width: what could not be read is said at once, with the way to try again', (tester) async {
      final semantics = tester.ensureSemantics();
      var again = 0;
      await pumpInMe(
        tester,
        width: width,
        textScale: 1.3,
        meList([
          MeNotice(
            text: 'Studio Lotus could not be read. What you see may be out of date.',
            action: 'Try again',
            actionKey: const ValueKey('again'),
            onAction: () => again++,
          ),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSemantics(find.byType(MeNotice)), isSemantics(isLiveRegion: true));
      await tester.tap(find.byKey(const ValueKey('again')));
      expect(again, 1);
      semantics.dispose();
    });
  }

  testWidgets('nothing here: a sentence, and the one thing that can be done, in the smallest window too', (tester) async {
    var done = 0;
    await pumpInMe(
      tester,
      width: 320,
      height: 240,
      textScale: 2,
      Scaffold(
        body: MeNothing(
          icon: Icons.event_outlined,
          text: 'Nothing is planned',
          hint: 'Your dates with every business appear here.',
          button: OutlinedButton(onPressed: () => done++, child: const Text('Find a place')),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Find a place'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find a place'));
    expect(done, 1);
  });

  testWidgets('a sign stands in the middle of the first line of what it is about, and is said', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(
      tester,
      meList(const [
        MeSignLine(
          Icons.place_outlined,
          said: 'Address',
          child: Text('12 rue des Halles, 34120 Pézenas, on the first floor of the house behind the market'),
        ),
      ]),
    );
    final sign = tester.getCenter(find.byIcon(Icons.place_outlined)), words = tester.getRect(find.textContaining('rue'));
    final line = words.height / (words.height / tester.getSize(find.byIcon(Icons.place_outlined)).height).round();
    expect(sign.dy - words.top, lessThan(line), reason: 'the first of its lines');
    expect(find.bySemanticsLabel(RegExp('Address')), findsOneWidget);
    semantics.dispose();
  });
}
