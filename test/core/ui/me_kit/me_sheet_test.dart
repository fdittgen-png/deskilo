// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What opens over a page of Me (docs/design/ME_DESIGN_LANGUAGE.md §4): at the desk a white panel at the end edge, on a
// phone a sheet from below, whatever asked for it. It has a name and a way to put it away, and a task asks before it loses
// what was typed.
import 'dart:async';
import 'dart:math' as math;

import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/app_date_picker.dart';
import 'package:deskilo/core/ui/app_sheet.dart';
import 'package:deskilo/core/ui/kit/copy_value.dart';
import 'package:deskilo/core/ui/me_kit/me_peek.dart';
import 'package:deskilo/core/ui/me_kit/me_side_panel.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

const _content = MeSheet(
  title: 'Desk P2',
  about: Text('Atelier du Marché'),
  button: FilledButton(onPressed: null, child: Text('Check in')),
  child: Text('what it says', key: ValueKey('content')),
);

Future<void> _ask(WidgetTester tester) async {
  await tester.tap(find.text('ask'));
  await tester.pumpAndSettle();
}

/// What lies over the page under the panel that opened last.
Color? _overThePage(WidgetTester tester) => tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.color;

void main() {
  for (final (name, show) in [
    ('a look at one thing', (BuildContext context) => MePeek.show<int>(context, builder: (_) => _content)),
    ('a sheet', (BuildContext context) => showAppSheet<int>(context: context, builder: (_) => _content)),
  ]) {
    testWidgets('$name lays the light veil over the page at the desk, and a tap on it puts it away', (tester) async {
      await pumpInMe(tester, width: 1440, height: 900, opener('ask', show));
      await _ask(tester);
      expect(_overThePage(tester), MeTokens.veil);
      await tester.tapAt(const Offset(200, 450));
      await tester.pumpAndSettle();
      expect(find.byType(MeSheet), findsNothing);
      expect(find.text('ask').hitTestable(), findsOneWidget);
    });

    testWidgets('$name opens at the end edge at the desk, 380 wide, with the page beside it', (tester) async {
      await pumpInMe(tester, width: 1440, height: 900, opener('ask', show));
      await _ask(tester);
      final panel = tester.getRect(find.byType(MeSheet));
      expect(panel.width, MeLayout.peekWidth);
      expect(panel.right, 1440 - MeLayout.dockInset);
      expect(find.text('ask'), findsOneWidget, reason: 'the page stays in sight');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MeSheet), findsNothing);
    });

    testWidgets('$name comes from below on a phone, and leaves the top of the page in sight', (tester) async {
      await pumpInMe(tester, opener('ask', show));
      await _ask(tester);
      expect(find.byType(MeSidePanel), findsNothing);
      final sheet = tester.getRect(find.byType(MeSheet));
      expect((sheet.left, sheet.width, sheet.bottom), (0, 390, 800));
      expect(sheet.top, greaterThanOrEqualTo(800 * (1 - MePeek.sheetHeightFactor)));
      await tester.tap(find.byKey(const ValueKey('me-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byType(MeSheet), findsNothing);
    });
  }

  testWidgets('what comes from below on a tablet is as wide whoever asks for it, with the page beside it', (tester) async {
    await pumpInMe(tester, width: 768, height: 1024, opener('ask', (c) => MePeek.show<int>(c, builder: (_) => _content)));
    await _ask(tester);
    final sheet = tester.getRect(find.byType(MeSheet));
    expect((sheet.width, sheet.center.dx), (MeLayout.sheetWidth, 384));
    await pumpInMe(tester, width: 768, height: 1024, opener('ask', (c) => showAppSheet<int>(context: c, builder: (_) => _content)));
    await _ask(tester);
    expect(tester.getRect(find.byType(MeSheet)).width, MeLayout.sheetWidth);
  });

  testWidgets('the panel itself answers what it is closed with', (tester) async {
    final answers = <int?>[];
    await pumpInMe(
      tester,
      width: 1440,
      height: 900,
      opener(
        'ask',
        (context) async => answers.add(
          await showMeSidePanel<int>(
            context,
            builder: (panel) => TextButton(onPressed: () => Navigator.of(panel).pop(7), child: const Text('seven')),
          ),
        ),
      ),
    );
    await _ask(tester);
    expect(_overThePage(tester), MeTokens.veil);
    await tester.tap(find.text('seven'));
    await tester.pumpAndSettle();
    expect(answers, [7]);
    expect(find.byType(MeSidePanel), findsNothing);
  });

  testWidgets('what a panel opens covers it: as wide, and nothing more is laid over the page', (tester) async {
    late BuildContext form;
    await pumpInMe(
      tester,
      width: 1440,
      height: 900,
      opener(
        'ask',
        (context) => showTask<void>(
          context,
          size: TaskSize.standard,
          builder: (_) => Builder(
            builder: (inside) {
              form = inside;
              return const Text('the form');
            },
          ),
        ),
      ),
    );
    await _ask(tester);
    final under = tester.getRect(find.byType(MeSidePanel));
    expect(_overThePage(tester), MeTokens.veil);
    unawaited(showAppSheet<int>(context: form, builder: (_) => _content));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(MeSidePanel).last), under);
    expect(_overThePage(tester), isNull);
  });

  testWidgets('on a phone a sheet lies over the bar at the foot of the page', (tester) async {
    await pumpInMe(
      tester,
      Scaffold(
        bottomNavigationBar: const SizedBox(height: 60, child: Text('the bar')),
        body: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => opener('ask', (context) => showAppSheet<int>(context: context, builder: (_) => _content)),
          ),
        ),
      ),
    );
    await _ask(tester);
    expect(tester.getRect(find.byType(MeSheet)).bottom, 800);
  });

  testWidgets('under less motion the panel is there at once', (tester) async {
    await pumpInMe(tester, width: 1440, reduced: true, opener('ask', (context) => MePeek.show<int>(context, builder: (_) => _content)));
    await tester.tap(find.text('ask'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getRect(find.byType(MeSheet)).right, 1440 - MeLayout.dockInset);
  });

  testWidgets('a choice between a few things has its name in Me, and none on a page of a business', (tester) async {
    void show(BuildContext context) => showAppSheet<int>(
      context: context,
      builder: (_) => const SheetChoices(title: 'Take a photo or choose one', children: [Text('two things')]),
    );
    await pumpInMe(tester, opener('ask', show));
    await _ask(tester);
    expect(find.widgetWithText(MeSheet, 'Take a photo or choose one'), findsOneWidget);
    await pumpInMe(tester, inMe: false, opener('ask', show));
    await _ask(tester);
    expect(find.text('two things'), findsOneWidget);
    expect(find.text('Take a photo or choose one'), findsNothing);
    expect(find.byType(MeSheet), findsNothing);
    await pumpInMe(tester, inMe: false, width: 1440, opener('ask', show));
    await _ask(tester);
    expect(find.byType(MeSidePanel), findsNothing, reason: 'a page of a business keeps its own sheets');
  });

  testWidgets('its name is a heading, its act stands at the end, and × is not the way to lose what was typed', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var asked = 0;
    await pumpInMe(
      tester,
      opener(
        'ask',
        (context) => MePeek.show<int>(
          context,
          builder: (_) => PopScope(canPop: false, onPopInvokedWithResult: (left, _) => left ? null : asked++, child: _content),
        ),
      ),
    );
    await _ask(tester);
    expect(tester.getSemantics(find.text('Desk P2')), isSemantics(isHeader: true));
    expect(
      tester.getTopLeft(find.text('Check in')).dy,
      greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('content'))).dy),
    );
    await tester.tap(find.byKey(const ValueKey('me-sheet-close')));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.byType(MeSheet), findsOneWidget);
    semantics.dispose();
  });

  for (final (name, show) in [
    ('a look at one thing', (BuildContext context) => MePeek.show<int>(context, builder: (_) => _content)),
    (
      'a sheet one types in',
      (BuildContext context) => showAppSheet<int>(context: context, isScrollControlled: true, builder: (_) => _content),
    ),
    ('a task', (BuildContext context) => showTask<int>(context, size: TaskSize.standard, builder: (_) => _content)),
  ]) {
    testWidgets('$name on a phone stands on the keyboard, once, with its act in sight', (tester) async {
      await pumpInMe(tester, width: 390, height: 844, opener('ask', show));
      await _ask(tester);
      final before = tester.getBottomLeft(find.text('Check in')).dy;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final after = tester.getBottomLeft(find.text('Check in')).dy;
      expect(after, lessThan(844 - 300));
      expect(after, greaterThanOrEqualTo(math.min(before, 844 - 300 - 48)), reason: 'the room of the keyboard is left once');
    });
  }

  testWidgets('what is long scrolls under the name, with the act in sight', (tester) async {
    await pumpInMe(
      tester,
      height: 500,
      textScale: 1.3,
      opener(
        'ask',
        (context) => MePeek.show<int>(
          context,
          builder: (_) => MeSheet(
            title: 'Reservation',
            button: FilledButton(onPressed: () {}, child: const Text('Check in')),
            child: ListView(children: [for (var i = 0; i < 40; i++) MeFact(Icons.schedule, 'line $i')]),
          ),
        ),
      ),
    );
    await _ask(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Check in')).bottom, lessThan(500));
    expect(find.text('Reservation').hitTestable(), findsOneWidget);
  });

  testWidgets('a fact that is taken elsewhere can be copied, the others are read', (tester) async {
    await pumpInMe(
      tester,
      meList(const [MeFact(Icons.link, 'https://example.test/meet', copies: true), MeFact(Icons.schedule, '9:00')]),
    );
    expect(find.byType(CopyValueButton), findsOneWidget);
    expect(tester.widget<CopyValueButton>(find.byType(CopyValueButton)).value, 'https://example.test/meet');
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('a period is chosen in a dialog at the desk of Me, and on the whole of a phone', (tester) async {
    void show(BuildContext context) => showAppDateRangePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
      helpText: 'At most 30 days',
    );
    await pumpInMe(tester, width: 1440, height: 900, opener('ask', show));
    await _ask(tester);
    final dialog = tester.getRect(find.byType(DateRangePickerDialog));
    expect(dialog.height, lessThanOrEqualTo(720));
    expect(find.text('At most 30 days'), findsOneWidget);
    // the letters of a test are as wide as they are high, and the framework's picker keeps its own on one line
    await pumpInMe(tester, width: 480, opener('ask', show));
    await _ask(tester);
    expect(tester.getSize(find.byType(DateRangePickerDialog)), const Size(480, 800));
  });
}
