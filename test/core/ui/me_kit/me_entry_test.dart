// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's entry (docs/design/ME_DESIGN_LANGUAGE.md §6): one thing of a person's, drawn as the calendar draws a date. A tap on
// it opens what it is about, its button does its one act; the bars of a page stand in one line; what is small in it is
// reached as easily as what is large; and it says itself as one sentence.
import 'package:deskilo/core/ui/me_kit/me_entry.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart' show LineInk, TileShape, WordsAndButton;

import 'me_host.dart';

const _hue = Color(0xFF3454D1);

Finder _bar() => find.byWidgetPredicate(
  (w) => w is DecoratedBox && w.decoration is ShapeDecoration && (w.decoration as ShapeDecoration).shape is StadiumBorder,
);

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('at $width: a tap on the words opens it, a tap on its button only does the act', (tester) async {
      var opened = 0, done = 0;
      await pumpInMe(
        tester,
        width: width,
        meList([
          MeEntry(
            key: const ValueKey('entry'),
            title: 'Desk P2',
            hue: _hue,
            lines: const [Text('Atelier du Marché')],
            button: FilledButton.tonal(
              key: const ValueKey('act'),
              onPressed: () => done++,
              child: const Text('Check in'),
            ),
            onTap: () => opened++,
          ),
        ]),
      );
      await tester.tap(find.text('Desk P2'));
      expect((opened, done), (1, 0));
      await tester.tap(find.text('Atelier du Marché'));
      expect((opened, done), (2, 0), reason: 'every line of it is the entry');
      await tester.tap(find.byKey(const ValueKey('act')));
      expect((opened, done), (2, 1));
    });
  }

  testWidgets('the bars and the titles of a page stand in one line, whatever the column before them says', (tester) async {
    await pumpInMe(
      tester,
      meList(const [
        MeEntry(title: 'morning', from: '9:00 AM', to: '6:00 PM'),
        MeEntry(title: 'evening', from: '10:45 PM'),
        MeEntry(title: 'a day', from: '19', to: 'May'),
      ]),
    );
    final titles = {for (final title in ['morning', 'evening', 'a day']) tester.getTopLeft(find.text(title)).dx};
    expect(titles, hasLength(1));
    expect({for (var i = 0; i < 3; i++) tester.getTopLeft(_bar().at(i)).dx}, hasLength(1));
    expect(tester.getSize(find.text('10:45 PM')).height, tester.getSize(find.text('19')).height, reason: 'on one line');
  });

  testWidgets('its button stands beside the words, and under them where they would have too little room', (tester) async {
    Widget entry() => meList([
      MeEntry(
        title: 'A place on the waiting list',
        from: '9:00 AM',
        lines: const [Text('Studio Lotus')],
        button: OutlinedButton(onPressed: () {}, child: const Text('Give up my place')),
        onTap: () {},
      ),
    ]);
    await pumpInMe(tester, entry(), width: 700);
    final words = find.text('A place on the waiting list'), button = find.byType(OutlinedButton);
    expect(tester.getRect(button).left, greaterThan(tester.getRect(words).right));
    expect(
      tester.getRect(button).center.dy,
      tester.getRect(find.byType(LineInk)).top + MeLayout.entryHeight / 2,
      reason: 'beside the first of its words, however many lines follow',
    );
    await pumpInMe(tester, entry(), width: 320);
    expect(tester.getRect(button).top, greaterThan(tester.getRect(find.text('Studio Lotus')).bottom - 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a small act in its lines is reached with a finger, beside its words too, and is not the entry', (
    tester,
  ) async {
    var opened = 0, again = 0;
    await pumpInMe(
      tester,
      meList([
        MeEntry(
          title: 'Desk P2',
          lines: [
            const Text('Reserved'),
            MeLineProblem('Could not be cancelled', action: 'Try again', onAction: () => again++),
          ],
          onTap: () => opened++,
        ),
      ]),
    );
    final act = tester.getRect(find.text('Try again'));
    expect(act.height, lessThan(24), reason: 'it takes no more room than its words');
    await tester.tapAt(act.center);
    await tester.tapAt(act.bottomCenter + const Offset(0, 6));
    expect((opened, again), (0, 2));
    await tester.tap(find.text('Desk P2'));
    expect((opened, again), (1, 2));
  });

  testWidgets('a screen reader hears one sentence, then the button and the act in its lines by themselves', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(
      tester,
      meList([
        MeEntry(
          title: 'Desk P2',
          said: 'Desk P2 at Atelier du Marché, reserved',
          lines: [
            const Text('Reserved'),
            MeLineProblem('Could not be cancelled', action: 'Try again', onAction: () {}),
          ],
          button: TextButton(onPressed: () {}, child: const Text('Check in')),
          onTap: () {},
        ),
      ]),
    );
    final spoken = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal()) node.getSemanticsData().label,
    ];
    expect(spoken.where((label) => label.contains('Desk P2')), hasLength(1));
    expect(spoken.first, 'Desk P2 at Atelier du Marché, reserved');
    expect(spoken, containsAllInOrder(['Could not be cancelled', 'Try again', 'Check in']));
    expect(
      tester.getSemantics(find.text('Try again')).rect.size.height,
      greaterThanOrEqualTo(48),
      reason: 'a full target for a screen reader too',
    );
    semantics.dispose();
  });

  testWidgets('an entry whose button opens it is met once: the keyboard goes to the button', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    await pumpInMe(
      tester,
      meList([
        MeEntry(
          title: 'Atelier du Marché',
          buttonOpens: true,
          button: TextButton(onPressed: () => opened++, child: const Text('Open')),
          onTap: () => opened++,
        ),
      ]),
    );
    await tester.tap(find.text('Atelier du Marché'));
    expect(opened, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(opened, 2);
    expect(
      tester.semantics.simulatedAccessibilityTraversal().where((node) => node.getSemanticsData().flagsCollection.isButton),
      hasLength(1),
    );
    semantics.dispose();
  });

  testWidgets('the open one is a block in its colour, and is said to be chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, meList([MeEntry(title: 'Léa', hue: _hue, open: true, onTap: () {})]));
    expect(tester.widget<TileShape>(find.byType(TileShape)).color, _hue);
    expect(_bar(), findsNothing, reason: 'the block has the band along its edge');
    expect(tester.getSemantics(find.text('Léa')), isSemantics(isSelected: true, isButton: true));
    semantics.dispose();
  });

  testWidgets('what stands wears the colour of its business; what waits, is over or lies behind does not', (tester) async {
    await pumpInMe(
      tester,
      meList(const [
        MeEntry(title: 'settled', hue: _hue),
        MeEntry(title: 'here', hue: _hue, standing: MeStanding.here),
        MeEntry(title: 'waiting', hue: _hue, standing: MeStanding.waiting),
        MeEntry(title: 'past', hue: _hue, standing: MeStanding.past),
        MeEntry(title: 'over', hue: _hue, standing: MeStanding.over),
      ]),
    );
    final bars = [
      for (final bar in tester.widgetList<DecoratedBox>(_bar())) (bar.decoration as ShapeDecoration).color,
    ];
    final quiet = MeTokens.light.interactiveBorder;
    expect(bars, [_hue, _hue, quiet, quiet, quiet]);
    expect(tester.widget<Text>(find.text('over')).style?.decoration, TextDecoration.lineThrough);
    expect(tester.widget<Text>(find.text('past')).style?.color, MeTokens.light.secondaryText);
  });

  testWidgets('a state is said with its sign: an hourglass while it waits, a tick while the person is there', (
    tester,
  ) async {
    await pumpInMe(
      tester,
      meList(const [
        MeStandingWords('Requested', standing: MeStanding.waiting),
        MeStandingWords('Here since 9:00', standing: MeStanding.here),
        MeStandingWords('Confirmed', standing: MeStanding.settled),
        MeStandingWords('Cancelled', standing: MeStanding.over),
      ]),
    );
    expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.block_rounded), findsOneWidget);
    expect(find.byType(Icon), findsNWidgets(3), reason: 'what is settled needs no sign');
  });

  testWidgets('its ink covers the whole line, with the button beside the words', (tester) async {
    await pumpInMe(
      tester,
      width: 700,
      meList([
        MeEntry(
          title: 'Desk P2',
          button: TextButton(onPressed: () {}, child: const Text('Check in')),
          onTap: () {},
        ),
      ]),
    );
    final ink = find.byType(LineInk), box = tester.renderObject<RenderBox>(ink);
    final lit = tester.widget<LineInk>(ink).getRectCallback(box)();
    expect(lit.width, greaterThan(box.size.width));
    expect(lit.size, tester.getSize(find.byType(WordsAndButton)));
  });

  testWidgets('it keeps its words at large letters and in a narrow window', (tester) async {
    for (final scale in const [1.3, 2.0]) {
      await pumpInMe(
        tester,
        width: 320,
        textScale: scale,
        meList([
          MeEntry(
            title: 'A long name of a place that goes on in a second line',
            from: '10:00 AM',
            to: '11:30 AM',
            lines: const [Text('Atelier du Marché'), MeStandingWords('Requested', standing: MeStanding.waiting)],
            button: FilledButton.tonal(onPressed: () {}, child: const Text('Check in')),
            onTap: () {},
          ),
        ]),
      );
      expect(tester.takeException(), isNull, reason: 'at $scale');
      expect(tester.getSize(find.text('10:00 AM')).height, lessThan(24 * scale), reason: 'the hour stays on one line');
    }
  });
}
