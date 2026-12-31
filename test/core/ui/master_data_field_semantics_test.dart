// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A country is typed letter by letter while the words of the page are given to a screen reader. In a browser every node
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

final _field = find.descendant(of: find.byKey(const ValueKey('field')), matching: find.byType(EditableText));

/// The window of the app: the pages, opened by their address, in a part of it with words of its own, as beside the menu
/// of a wide window.
Widget _app(Widget home) => MaterialApp.router(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => Semantics(container: true, child: ViewFocusKeeper(child: child!)),
  routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => home)]),
);

/// A form with the country, or with [currency] the currency, between two other fields.
Widget _form(TextEditingController chosen, {bool currency = false}) => Material(
  child: ListView(
    children: [
      const TextField(decoration: InputDecoration(labelText: 'Name')),
      if (currency)
        CurrencyField(controller: chosen, label: 'Currency', textKey: const ValueKey('field'))
      else
        CountryField(controller: chosen, textKey: const ValueKey('field')),
      const TextField(decoration: InputDecoration(labelText: 'City')),
    ],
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
  for (final width in const [360.0, 1440.0]) {
    for (final inTask in const [true, false]) {
      final place = '${inTask ? 'a task over the page' : 'a page'} at ${width.toInt()}';

      /// Opens the form with [country] in its field.
      Future<void> open(WidgetTester tester, TextEditingController country) async {
        tester.view
          ..physicalSize = Size(width, 900)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(
            !inTask
                ? Scaffold(body: _form(country))
                : Scaffold(
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () => showTask<void>(context, size: TaskSize.standard, builder: (_) => _form(country)),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
          ),
        );
        if (inTask) await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      testWidgets('letters typed into the empty field choose the country, in $place', (tester) async {
        final semantics = tester.ensureSemantics();
        final country = TextEditingController();
        addTearDown(country.dispose);
        await open(tester, country);
        final input = await _enter(tester);
        expect(find.textContaining(' · '), findsWidgets, reason: 'the list is open');
        await input.type('fra');
        expect(tester.widget<EditableText>(_field).controller.text, 'fra');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(country.text, 'FR');
        semantics.dispose();
      });

      testWidgets('a country that is cleared can be typed anew, in $place', (tester) async {
        final semantics = tester.ensureSemantics();
        final country = TextEditingController(text: 'FR');
        addTearDown(country.dispose);
        await open(tester, country);
        final input = await _enter(tester);
        tester.testTextInput.updateEditingValue(TextEditingValue.empty);
        await tester.pumpAndSettle();
        await input.type('ger');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(country.text, 'DE');
        semantics.dispose();
      });
    }
  }

  testWidgets('a country is picked from the open list through the words of the page', (tester) async {
    final semantics = tester.ensureSemantics();
    final country = TextEditingController();
    addTearDown(country.dispose);
    await tester.pumpWidget(_app(Scaffold(body: _form(country))));
    final input = await _enter(tester);
    await input.type('ger');
    final offer = tester.getSemantics(find.textContaining(' · DE'));
    offer.owner!.performAction(offer.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(country.text, 'DE');
    semantics.dispose();
  });

  testWidgets('a currency is typed letter by letter as a country is', (tester) async {
    final semantics = tester.ensureSemantics();
    final currency = TextEditingController();
    addTearDown(currency.dispose);
    await tester.pumpWidget(_app(Scaffold(body: _form(currency, currency: true))));
    final input = await _enter(tester);
    await input.type('chf');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(currency.text, 'CHF');
    semantics.dispose();
  });
}
