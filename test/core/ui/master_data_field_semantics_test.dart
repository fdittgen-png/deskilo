// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A country and a currency are typed letter by letter while the words of the page are given to a screen reader. In a browser every node
// of these words is an element of the page and a field for text is a real input in its node: an element that gets another
// parent is taken out of the page and put in again, and an input in it loses the cursor. The test types as the browser
// does: a letter arrives only while the field and all that lies around it are where they were when the cursor came.
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/country_field.dart';
import 'package:deskilo/core/ui/currency_field.dart';
import 'package:deskilo/core/ui/view_focus_keeper.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final _field = find.descendant(of: find.byKey(const ValueKey('entry')), matching: find.byType(EditableText));

/// The window of the app: the pages, opened by their address, in a part of it with words of its own, as beside the menu
/// of a wide window.
Widget _app(Widget home) => MaterialApp.router(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => Semantics(container: true, child: ViewFocusKeeper(child: child!)),
  routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => home)]),
);

/// A field of this kind: how it is built, what is typed, and what it then holds; the same for a value it starts with.
typedef _Kind = ({
  String name,
  Widget Function(TextEditingController) field,
  String typed,
  String chosen,
  String before,
  String anew,
  String after,
});

final _kinds = <_Kind>[
  (
    name: 'country',
    field: (controller) => CountryField(controller: controller, textKey: const ValueKey('entry')),
    typed: 'fra',
    chosen: 'FR',
    before: 'FR',
    anew: 'ger',
    after: 'DE',
  ),
  (
    name: 'currency',
    field: (controller) => CurrencyField(controller: controller, label: 'Currency', textKey: const ValueKey('entry')),
    typed: 'chf',
    chosen: 'CHF',
    before: 'EUR',
    anew: 'usd',
    after: 'USD',
  ),
];

/// A form with [entry] between two other fields, or as the last of many when it stands [atTheEnd].
Widget _form(Widget entry, {bool atTheEnd = false}) => Material(
  child: SingleChildScrollView(
    child: Column(
      children: [
        for (var i = 0; i < (atTheEnd ? 14 : 1); i++) TextField(decoration: InputDecoration(labelText: 'Name $i')),
        entry,
        const TextField(decoration: InputDecoration(labelText: 'City')),
      ],
    ),
  ),
);

/// The nodes from the field up to the window, by their numbers.
List<int> _around(WidgetTester tester) => [
  for (SemanticsNode? node = tester.getSemantics(_field); node != null; node = node.parent) node.id,
];

/// The input a browser puts into the page for the field.
class _BrowserInput {
  _BrowserInput(this.tester) : _place = _around(tester);

  final WidgetTester tester;

  /// Where the input stood when the cursor came into it.
  final List<int> _place;

  /// Whether the input still has the cursor: none of the elements around it was moved.
  bool get hasCursor => _around(tester).join(' ') == _place.join(' ');

  /// Types [letters] one after the other, each at the end of what the field holds; without the cursor they go nowhere.
  Future<void> type(String letters) async {
    for (final letter in letters.split('')) {
      if (!hasCursor) return;
      final text = tester.widget<EditableText>(_field).controller.text + letter;
      tester.testTextInput.updateEditingValue(
        TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)),
      );
      await tester.pumpAndSettle();
    }
  }
}

/// Puts the cursor into the field the way a browser does it: through the words of the page.
Future<_BrowserInput> _enter(WidgetTester tester) async {
  final input = _BrowserInput(tester);
  final node = tester.getSemantics(_field);
  node.owner!.performAction(node.id, SemanticsAction.focus);
  await tester.pumpAndSettle();
  expect(tester.widget<EditableText>(_field).focusNode.hasFocus, isTrue);
  return input;
}

void main() {
  for (final kind in _kinds) {
    for (final width in const [360.0, 1440.0]) {
      for (final inTask in const [true, false]) {
        for (final atTheEnd in const [false, true]) {
          final place =
              '${inTask ? 'a task over the page' : 'a page'} at ${width.toInt()}'
              '${atTheEnd ? ', at the end of the form with double text' : ''}';

          /// Opens the form with [entry] in the field.
          Future<void> open(WidgetTester tester, TextEditingController entry) async {
            tester.view
              ..physicalSize = Size(width, 900)
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            if (atTheEnd) {
              tester.platformDispatcher.textScaleFactorTestValue = 2;
              addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            }
            final form = _form(kind.field(entry), atTheEnd: atTheEnd);
            await tester.pumpWidget(
              _app(
                !inTask
                    ? Scaffold(body: form)
                    : Scaffold(
                        body: Builder(
                          builder: (context) => TextButton(
                            onPressed: () => showTask<void>(context, size: TaskSize.standard, builder: (_) => form),
                            child: const Text('Open'),
                          ),
                        ),
                      ),
              ),
            );
            if (inTask) await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await tester.ensureVisible(_field);
            await tester.pumpAndSettle();
          }

          /// Checks that the list is open, above a field at the end of the form.
          void expectOpen(WidgetTester tester) {
            final entry = find.textContaining(' · ').hitTestable();
            expect(entry, findsWidgets, reason: 'the list is open');
            final above = tester.getCenter(entry.first).dy < tester.getCenter(_field).dy;
            if (atTheEnd) expect(above, isTrue, reason: 'the list lies where there is more room');
          }

          testWidgets('letters typed into the empty ${kind.name} field choose the entry, in $place', (tester) async {
            final semantics = tester.ensureSemantics();
            final entry = TextEditingController();
            addTearDown(entry.dispose);
            await open(tester, entry);
            final input = await _enter(tester);
            expectOpen(tester);
            await input.type(kind.typed);
            expect(tester.widget<EditableText>(_field).controller.text, kind.typed);
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            expect(entry.text, kind.chosen);
            semantics.dispose();
          });

          testWidgets('a ${kind.name} that is cleared can be typed anew, in $place', (tester) async {
            final semantics = tester.ensureSemantics();
            final entry = TextEditingController(text: kind.before);
            addTearDown(entry.dispose);
            await open(tester, entry);
            final input = await _enter(tester);
            tester.testTextInput.updateEditingValue(TextEditingValue.empty);
            await tester.pumpAndSettle();
            await input.type(kind.anew);
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            expect(entry.text, kind.after);
            semantics.dispose();
          });
        }
      }
    }
  }
}
