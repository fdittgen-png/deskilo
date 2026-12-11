// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4936 — on a large desk the top bar shows the search as a field that
// reads "Search" with the platform's key (the keys overlay's own label),
// named with that key for a screen reader. Where room runs out the field
// is the first to give way, back to its icon; then the controls leave by
// their priority — and the page's name is never cut. Tab meets the search
// first in the bar.
import 'package:deskilo/app/shell/desk_search_field.dart';
import 'package:deskilo/app/shell/desk_top_bar.dart';
import 'package:deskilo/app/shell/shell_app_bar.dart';
import 'package:deskilo/core/shortcuts/app_shortcuts.dart';
import 'package:deskilo/core/ui/kit/row_menu.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

ShellBarControl _control(String id, int rank, {bool leaves = true}) =>
    ShellBarControl(
      id: id,
      rank: rank,
      button: IconButton(
        key: ValueKey(id),
        icon: const Icon(Icons.circle),
        tooltip: id,
        onPressed: () {},
      ),
      entry: leaves ? RowAction(id: id, label: id, onSelected: () {}) : null,
    );

var _opened = 0;

final _controls = [
  ShellBarControl(
    id: shellSearchButtonId,
    rank: 1,
    button: IconButton(
      key: const ValueKey(shellSearchButtonId),
      icon: const Icon(Icons.search),
      tooltip: 'Search',
      onPressed: () => _opened++,
    ),
    entry: RowAction(id: shellSearchButtonId, label: 'Search', onSelected: () {}),
    wide: (
      button: DeskSearchField(onPressed: () => _opened++),
      width: deskSearchFieldWidth,
    ),
  ),
  _control(shellEventsBellId, 0, leaves: false),
  _control('settings', 2),
  _control('account', 0, leaves: false),
];

/// The bar [barWidth] wide in a window [window] wide, under [name].
Future<void> _pump(
  WidgetTester tester, {
  double window = 1440,
  required double barWidth,
  String name = 'Members',
  TargetPlatform? platform,
  bool crumb = false,
}) async {
  tester.view.physicalSize = Size(window, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final painter = TextPainter(
    text: TextSpan(text: name, style: const TextStyle(fontSize: 22)),
    textDirection: TextDirection.ltr,
  )..layout();
  addTearDown(painter.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: barWidth,
            child: DeskTopBar(
              titleWidth: painter.width,
              controls: _controls,
              title: ({required wraps}) {
                final text = Text(
                  name,
                  key: const ValueKey('name'),
                  maxLines: wraps ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                );
                // A crumb takes the focus, as the desk's crumbs do.
                return crumb
                    ? TextButton(onPressed: () {}, child: text)
                    : text;
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

bool _cut(WidgetTester tester) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: _k('name'), matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

void main() {
  testWidgets('a large desk shows the field: "Search" with the platform\'s '
      'key, named with it, opening search', (tester) async {
    await _pump(tester, barWidth: 1160);
    expect(_k('shell-search-field'), findsOneWidget);
    expect(_k(shellSearchButtonId), findsNothing);
    final key = appShortcut(
      AppShortcutId.search,
    ).chords.first.label(TargetPlatform.android);
    expect(key, 'Ctrl+K');
    expect(
      tester.widget<Text>(_k('shell-search-field-shortcut')).data,
      key,
    );
    expect(find.bySemanticsLabel('Search (Ctrl+K)'), findsOneWidget);
    final before = _opened;
    await tester.tap(_k('shell-search-field'));
    expect(_opened, before + 1);
  });

  testWidgets('on a Mac the field shows ⌘K, as the keys overlay does', (
    tester,
  ) async {
    await _pump(tester, barWidth: 1160, platform: TargetPlatform.macOS);
    expect(tester.widget<Text>(_k('shell-search-field-shortcut')).data, '⌘K');
    expect(find.bySemanticsLabel('Search (⌘K)'), findsOneWidget);
  });

  testWidgets('below the large window the desk keeps the icon', (
    tester,
  ) async {
    await _pump(tester, window: 1024, barWidth: 943);
    expect(_k('shell-search-field'), findsNothing);
    expect(_k(shellSearchButtonId), findsOneWidget);
  });

  testWidgets('a narrow desk bar: the field gives way to its icon first, '
      'then the controls fold, and the name is never cut', (tester) async {
    const name = 'Subscriptions and plans';
    // Room for the name and every icon, not for the field.
    await _pump(tester, barWidth: 800, name: name);
    expect(_k('shell-search-field'), findsNothing);
    expect(_k(shellSearchButtonId), findsOneWidget);
    expect(_k('shell-overflow-button'), findsNothing);
    expect(_cut(tester), isFalse);

    // Narrower: the search leaves the bar behind the overflow button.
    await _pump(tester, barWidth: 700, name: name);
    expect(_k('shell-search-field'), findsNothing);
    expect(_k('shell-overflow-button'), findsOneWidget);
    expect(_cut(tester), isFalse);
  });

  testWidgets('Tab meets the search first in the bar', (tester) async {
    await _pump(tester, barWidth: 1160, crumb: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(
      find.ancestor(
        of: find.byElementPredicate((e) => e == focused),
        matching: _k('shell-search-field'),
      ),
      findsOneWidget,
    );
  });
}
