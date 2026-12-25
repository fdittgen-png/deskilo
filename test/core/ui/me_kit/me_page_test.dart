// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The frame every page of Me stands in (docs/design/ME_DESIGN_LANGUAGE.md §4): its name and its tools, what it is narrowed
// by, what could not be read, then its things, in that order at every width. A tool that has no room is behind the three
// dots and never lost; a page over another one has its way back; nothing moves while a page is read again.
import 'package:deskilo/core/ui/board/board_tools.dart';
import 'package:deskilo/core/ui/me_kit/me_page.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

MePage _page({
  MeSearch? search,
  List<BoardTool> tools = const [],
  List<Widget> narrowing = const [],
  List<Widget> said = const [],
  Widget? back,
  bool inPanel = false,
  bool reading = false,
}) => MePage(
  title: 'Messages',
  about: const Text('3 unread'),
  search: search,
  tools: tools,
  narrowing: narrowing,
  said: said,
  back: back,
  inPanel: inPanel,
  reading: reading,
  child: const Align(alignment: Alignment.topLeft, child: Text('the things', key: ValueKey('things'))),
);

List<BoardTool> _tools(List<String> done) => [
  for (final (name, place) in [
    ('Write', BoardToolPlace.primary),
    ('Find people nearby', BoardToolPlace.beside),
    ('Starred', BoardToolPlace.menu),
  ])
    BoardTool.keyed(
      key: ValueKey(name),
      icon: Icons.add,
      label: name,
      place: place,
      onPressed: () => done.add(name),
    ),
];

void main() {
  for (final width in const [320.0, 390.0, 1440.0]) {
    testWidgets('at $width: name, narrowing, what could not be read, things, one under the other', (tester) async {
      await pumpInMe(
        tester,
        width: width,
        _page(narrowing: const [Text('narrowed')], said: const [Text('not read')], tools: _tools([])),
      );
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(
        [top('Messages'), top('3 unread'), top('narrowed'), top('not read'), top('the things')],
        isA<List<double>>().having((tops) => [...tops]..sort(), 'from above to below', [
          top('Messages'),
          top('3 unread'),
          top('narrowed'),
          top('not read'),
          top('the things'),
        ]),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width: every tool is reached, beside the name or behind the three dots', (tester) async {
      final done = <String>[];
      await pumpInMe(tester, width: width, _page(tools: _tools(done)));
      for (final name in ['Write', 'Find people nearby', 'Starred']) {
        if (find.byKey(ValueKey(name)).evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('me-page-more')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey(name)));
        await tester.pumpAndSettle();
      }
      expect(done, ['Write', 'Find people nearby', 'Starred']);
    });
  }

  testWidgets('at the desk the tools have their names; on a phone the first keeps its place as a sign', (tester) async {
    await pumpInMe(tester, width: 1440, _page(tools: _tools([])));
    expect(find.widgetWithText(FilledButton, 'Write'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Find people nearby'), findsOneWidget);
    expect(find.byKey(const ValueKey('Starred')), findsNothing, reason: 'rare: always behind the dots');
    await pumpInMe(tester, _page(tools: _tools([])));
    expect(find.byTooltip('Write'), findsOneWidget);
    expect(find.text('Find people nearby'), findsNothing);
  });

  testWidgets('a page over another one has its way back, one beside a list has none', (tester) async {
    await pumpInMe(
      tester,
      opener('go', (context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _page()))),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-page-back')));
    await tester.pumpAndSettle();
    expect(find.text('go'), findsOneWidget);

    await pumpInMe(
      tester,
      opener('go', (context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _page(inPanel: true)))),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Messages'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('the shell lends the head its menu and the person; a page over another one leaves them out', (tester) async {
    Widget shell(Widget page) => MePageScope(
      start: const Icon(Icons.menu, key: ValueKey('menu')),
      above: const Text('Personal'),
      end: const Icon(Icons.person, key: ValueKey('person')),
      child: page,
    );
    await pumpInMe(tester, shell(_page()));
    expect(find.byKey(const ValueKey('menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('person')), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    await pumpInMe(tester, shell(_page(back: const BackButton())));
    expect(find.byType(BackButton), findsOneWidget);
    for (final key in ['menu', 'person']) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
  });

  testWidgets('under a shell that says the name already the page does not say it again', (tester) async {
    await pumpInMe(tester, MePageScope(titled: false, child: _page()));
    expect(find.text('Messages'), findsNothing);
    expect(find.text('the things'), findsOneWidget);
  });

  testWidgets('its list ends clear of the bar that floats over the foot of the page', (tester) async {
    late EdgeInsets ends;
    await pumpInMe(
      tester,
      Scaffold(
        extendBody: true,
        bottomNavigationBar: const SizedBox(height: 72),
        body: Builder(
          builder: (context) {
            ends = MePage.listPadding(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(ends.bottom, 72 + MeSpace.s8);
  });

  testWidgets('its name is a heading, and nothing moves while the page is read again', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, _page());
    expect(tester.getSemantics(find.text('Messages')), isSemantics(label: 'Messages', isHeader: true));
    final before = tester.getTopLeft(find.byKey(const ValueKey('things')));
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(390, 800);
    // a line that runs never settles
    await tester.pumpWidget(MaterialApp(theme: meTheme(), home: _page(reading: true)));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('things'))), before);
    semantics.dispose();
  });

  group('the search', () {
    MeSearch search(List<String> typed, {bool leads = false, MeAsk? ask}) => MeSearch(
      hint: 'Search in messages',
      onChanged: typed.add,
      leads: leads,
      ask: ask,
      fieldKey: const ValueKey('field'),
      openKey: const ValueKey('open'),
    );

    testWidgets('is a field beside the name at the desk, and a sign that opens one on a phone', (tester) async {
      final typed = <String>[];
      await pumpInMe(tester, width: 1440, _page(search: search(typed)));
      expect(find.byKey(const ValueKey('field')), findsOneWidget);
      expect(find.byKey(const ValueKey('open')), findsNothing);

      await pumpInMe(tester, _page(search: search(typed)));
      expect(find.byKey(const ValueKey('field')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('field')), 'léa');
      expect(typed.last, 'léa');
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(typed.last, '', reason: 'put away, it narrows nothing any more');
      expect(find.text('Messages'), findsOneWidget);
    });

    testWidgets('of a page that is there to look for something is in sight at every width', (tester) async {
      for (final width in const [320.0, 390.0, 1440.0]) {
        await pumpInMe(tester, width: width, _page(search: search([], leads: true)));
        expect(find.byKey(const ValueKey('field')), findsOneWidget, reason: 'at $width');
        expect(find.text('Messages'), findsOneWidget);
      }
    });

    testWidgets('that others have to answer is sent when the person asks for it', (tester) async {
      final asked = <String>[];
      await pumpInMe(
        tester,
        width: 1440,
        _page(
          search: search([], ask: (label: 'Search', key: const ValueKey('send'), send: asked.add)),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('field')), 'yoga');
      expect(asked, isEmpty);
      await tester.tap(find.byKey(const ValueKey('send')));
      expect(asked, ['yoga']);
    });
  });
}
