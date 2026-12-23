// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the kit's search box: every keystroke reaches the list, the
// clear button appears once something is typed and empties the search, an
// action sits at its end, and the bare variant has no border for a bar title.
import 'package:deskilo/core/ui/kit/search_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(home: Scaffold(body: child)),
);

void main() {
  testWidgets('typing narrows, the clear button empties it', (tester) async {
    final controller = TextEditingController();
    final seen = <String>[];
    await _pump(
      tester,
      AppSearchField(
        controller: controller,
        label: 'Search',
        onChanged: seen.add,
        clearKey: const ValueKey('clear'),
      ),
    );
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byKey(const ValueKey('clear')), findsNothing, reason: 'nothing to clear yet');

    await tester.enterText(find.byType(TextField), 'rent');
    await tester.pump();
    expect(seen.last, 'rent');
    await tester.tap(find.byKey(const ValueKey('clear')));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(seen.last, '', reason: 'the list is told the search is empty');
    expect(find.byKey(const ValueKey('clear')), findsNothing);
  });

  testWidgets('without a controller it still reports what is typed', (tester) async {
    String? last;
    await _pump(tester, AppSearchField(hint: 'Find', onChanged: (v) => last = v));
    final semantics = tester.ensureSemantics();
    String name() => tester.getSemantics(find.byType(EditableText)).label;
    expect(name(), 'Find');
    expect(find.byType(IconButton), findsNothing);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();
    expect(last, 'a');
    // the hint went away with the first letter, the name did not
    expect(name(), 'Find');
    await tester.tap(find.byTooltip('Clear the text'));
    await tester.pump();
    expect(last, '');
    semantics.dispose();
  });

  testWidgets('the field stays the same one while a person types', (tester) async {
    final semantics = tester.ensureSemantics();
    final typed = TextEditingController();
    addTearDown(typed.dispose);
    await _pump(
      tester,
      Column(
        children: [
          AppSearchField(key: const ValueKey('hint'), hint: 'Filter', onChanged: (_) {}),
          AppSearchField(key: const ValueKey('label'), label: 'Search', onChanged: (_) {}),
          NamedByHint(
            key: const ValueKey('plain'),
            controller: typed,
            name: 'Find a place',
            child: TextField(controller: typed, decoration: const InputDecoration(hintText: 'Find a place')),
          ),
        ],
      ),
    );
    for (final (key, name) in const [('hint', 'Filter'), ('label', 'Search'), ('plain', 'Find a place')]) {
      final field = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));
      final empty = tester.getSemantics(field).id;
      expect(tester.getSemantics(field).label, name);
      await tester.enterText(field, 'rent');
      await tester.pumpAndSettle();
      // With a screen reader the browser makes a new, empty field for a new node: what was typed would be gone.
      expect(tester.getSemantics(field).id, empty, reason: 'the field "$name" was replaced by another one');
      expect(tester.getSemantics(field).label, name);
    }
    semantics.dispose();
  });

  testWidgets('an action sits at its end; bare has no border and no icon', (tester) async {
    var browsed = 0;
    await _pump(
      tester,
      Column(
        children: [
          AppSearchField(
            onChanged: (_) {},
            action: IconButton(key: const ValueKey('browse'), onPressed: () => browsed++, icon: const Icon(Icons.list)),
          ),
          AppSearchField(key: const ValueKey('bare'), onChanged: (_) {}, bare: true, hint: 'Messages'),
        ],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('browse')));
    expect(browsed, 1);
    final bare = tester.widget<TextField>(
      find.descendant(of: find.byKey(const ValueKey('bare')), matching: find.byType(TextField)),
    );
    expect(bare.decoration!.border, InputBorder.none);
    expect(bare.decoration!.prefixIcon, isNull);
    expect(bare.textInputAction, TextInputAction.search);
  });
}
