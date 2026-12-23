// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3927 — on the desk a page whose bar would hold only the place's name
// draws no bar and still tells its name; a bar with a control is drawn; off
// the desk the bar is drawn as before. #4492 — the bar's one main action, the
// worded More behind which the other actions stand, and the bottom bar's
// buttons kept to the page's column.
import 'package:deskilo/core/ui/kit/bar_title.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/page_bar.dart';
import 'package:deskilo/core/ui/kit/page_more_menu.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/core/ui/kit/record_pane_bar.dart';
import 'package:deskilo/core/ui/kit/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String?> _pump(
  WidgetTester tester, {
  String? place,
  List<Widget> actions = const [],
}) async {
  Widget page = Builder(
    builder: (context) => Scaffold(
      appBar: pageBar(context, title: 'Colours', actions: actions),
      body: const Text('body'),
    ),
  );
  if (place != null) page = DeskPlaceLabel(label: place, child: page);
  await tester.pumpWidget(
    MaterialApp(
      home: PageNameScope(path: '/settings/colours', child: page),
    ),
  );
  await tester.pump();
  // The name, as a widget under the scope reads it.
  return PageNameScope.nameOf(tester.element(find.text('body')));
}

/// Lets a menu open or close: two bounded frames past its animation.
Future<void> _menu(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('on the desk, the title only: no bar, the name is told', (
    tester,
  ) async {
    final name = await _pump(tester, place: 'Colours');
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Colours'), findsNothing);
    expect(tester.getTopLeft(find.text('body')).dy, 0);
    expect(name, 'Colours');
  });

  testWidgets('a name still read is a grey line in the bar of a page and of a '
      'record beside its list', (tester) async {
    for (final bar in [titledPageBar, titledRecordPaneBar]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                Scaffold(appBar: bar(context, title: const BarTitle.loading())),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(SkeletonLine),
        ),
        findsOneWidget,
      );
      expect(find.text(''), findsNothing);
    }
  });

  testWidgets('on the desk, with an action: a bar', (tester) async {
    await _pump(
      tester,
      place: 'Colours',
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.add))],
    );
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('on the desk, a name that is not the place\'s: a bar with it', (
    tester,
  ) async {
    await _pump(tester, place: 'Settings');
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Colours'), findsOneWidget);
  });

  testWidgets('off the desk: the bar as before', (tester) async {
    final name = await _pump(tester);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Colours'), findsOneWidget);
    expect(name, 'Colours');
  });

  testWidgets('#4492 the main action of a bar is a filled, worded button '
      'under its own key', (tester) async {
    var pressed = 0;
    await _pump(
      tester,
      place: 'Colours',
      actions: [
        pageBarAction(
          key: const ValueKey('colours-new'),
          label: 'New colour',
          onPressed: () => pressed++,
        ),
      ],
    );
    final button = find.byKey(const ValueKey('colours-new'));
    expect(tester.widget(button), isA<FilledButton>());
    expect(
      find.descendant(of: button, matching: find.text('New colour')),
      findsOneWidget,
    );
    await tester.tap(button);
    expect(pressed, 1);
  });

  testWidgets('#4492 a page\'s other actions are behind one worded More: a '
      'heading does nothing, a line runs its own action', (tester) async {
    final ran = <String>[];
    await _pump(
      tester,
      actions: [
        PageMoreMenu(
          key: const ValueKey('colours-more'),
          entries: [
            const PageMoreEntry.heading(
              key: ValueKey('colours-more-corrections'),
              label: 'Corrections',
            ),
            PageMoreEntry(
              key: const ValueKey('colours-rename'),
              label: 'Rename the colour',
              onSelected: () => ran.add('rename'),
            ),
            PageMoreEntry(
              key: const ValueKey('colours-retire'),
              label: 'Retire the colour',
              onSelected: () => ran.add('retire'),
            ),
          ],
        ),
      ],
    );
    final more = find.byKey(const ValueKey('colours-more'));
    // a word, never an unnamed icon
    expect(find.descendant(of: more, matching: find.text('More')), findsOneWidget);
    await tester.tap(more);
    await _menu(tester);
    expect(find.text('CORRECTIONS'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('colours-more-corrections')));
    await _menu(tester);
    expect(ran, isEmpty, reason: 'a heading is not an action');
    await tester.tap(find.byKey(const ValueKey('colours-retire')));
    await _menu(tester);
    expect(ran, ['retire']);
  });

  testWidgets('#4492 a More with nothing to do is not drawn', (tester) async {
    await _pump(
      tester,
      actions: const [
        PageMoreMenu(
          key: ValueKey('colours-more'),
          entries: [
            PageMoreEntry.heading(
              key: ValueKey('colours-more-corrections'),
              label: 'Corrections',
            ),
          ],
        ),
      ],
    );
    expect(find.text('More'), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
  });

  testWidgets('#4492 the bottom bar keeps its buttons to the page\'s column '
      'when one is given, and shares the whole width otherwise', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> widthWith(double? maxWidth) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BottomActionBar(
              maxWidth: maxWidth,
              actions: [
                FilledButton(
                  key: const ValueKey('colours-save'),
                  onPressed: () {},
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      );
      return tester.getSize(find.byKey(const ValueKey('colours-save'))).width;
    }

    expect(await widthWith(null), greaterThan(1100));
    expect(await widthWith(720), 720);
    // centred under the column
    final box = tester.getRect(find.byKey(const ValueKey('colours-save')));
    expect(box.center.dx, 600);
  });

  // A record's bar named by words and its number: the number alone where the
  // words do not fit, the whole name for a screen reader; never cut.
  const title = BarTitle('Invoice INV-2026-0001', whenCut: 'INV-2026-0001');

  Future<void> titled(
    WidgetTester tester,
    double width,
    PreferredSizeWidget Function(BuildContext) bar,
  ) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) =>
              Scaffold(appBar: bar(context), body: const Text('body')),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a page bar with a number: the whole name where it fits, the '
      'number alone where it does not', (tester) async {
    final semantics = tester.ensureSemantics();
    PreferredSizeWidget bar(BuildContext context) =>
        titledPageBar(context, title: title);
    await titled(tester, 1200, bar);
    expect(find.text(title.text), findsOneWidget);
    await titled(tester, 120, bar);
    expect(find.text(title.text), findsNothing);
    expect(find.text(title.whenCut!), findsOneWidget);
    expect(find.bySemanticsLabel(title.text), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a page bar with a number tells the desk its whole name', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PageNameScope(
          path: '/invoices/1',
          child: Builder(
            builder: (context) => Scaffold(
              appBar: titledPageBar(context, title: title),
              body: const Text('body'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(PageNameScope.nameOf(tester.element(find.text('body'))), title.text);
  });

  testWidgets('a record pane with a number: its close, and the number alone '
      'where the words do not fit', (tester) async {
    var closed = 0;
    PreferredSizeWidget bar(BuildContext context) => titledRecordPaneBar(
      context,
      title: title,
      onClose: () => closed++,
      closeKey: const ValueKey('invoice-close'),
    );
    await titled(tester, 1200, bar);
    expect(find.text(title.text), findsOneWidget);
    await titled(tester, 180, bar);
    expect(find.text(title.whenCut!), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await tester.tap(find.byKey(const ValueKey('invoice-close')));
    expect(closed, 1);
  });

  testWidgets('a record pane without a number keeps its words on one line', (
    tester,
  ) async {
    await titled(
      tester,
      1200,
      (context) => recordPaneBar(context, title: 'Supplier'),
    );
    final text = tester.widget<Text>(find.text('Supplier'));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('a page with no name of its own: its way back and its actions, '
      'and no bar where it has neither', (tester) async {
    await titled(
      tester,
      1200,
      (context) => untitledPageBar(
        context,
        actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.add))],
      ),
    );
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    await titled(tester, 1200, untitledPageBar);
    expect(find.byType(AppBar), findsNothing);
    expect(tester.getTopLeft(find.text('body')).dy, 0);
  });
}
