// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3563 -- a field that names master data is a lookup: the options list the
// catalogue (name · code, in the reader's language), typing searches name and
// code ignoring case and accents, a typed or pasted valid code is accepted, a
// code outside the catalogue shows its error and is never cleared, and a pick
// stores the ISO code.
import 'package:deskilo/core/ui/country_field.dart';
import 'package:deskilo/core/ui/currency_field.dart';
import 'package:deskilo/core/ui/master_data_field.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
);

const _key = ValueKey('country-test');
const _before = ValueKey('before-test');
const _next = ValueKey('next-test');

/// Types [text] into the lookup.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(_key), text);
  await tester.pumpAndSettle();
}

/// Touches what [target] finds.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Presses [key] on a keyboard.
Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// The first entry of the open list.
String _firstOffer(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: find.byType(ListTile).first, matching: find.byType(Text))).data!;

/// The text inside the field keyed [key].
EditableText _editable(WidgetTester tester, Key key) =>
    tester.widget<EditableText>(find.descendant(of: find.byKey(key), matching: find.byType(EditableText)));

/// What the lookup shows.
String _shown(WidgetTester tester) => _editable(tester, _key).controller.text;

/// The entry drawn as marked, or null.
String? _marked(WidgetTester tester) {
  final entry = find.byWidgetPredicate((w) => w is ListTile && w.selected);
  if (entry.evaluate().isEmpty) return null;
  return tester.widget<Text>(find.descendant(of: entry, matching: find.byType(Text))).data;
}

/// Whether the field keyed [key] has the focus.
bool _hasFocus(WidgetTester tester, Key key) => _editable(tester, key).focusNode.hasFocus;

void main() {
  test('search folds case and accents and matches name or code', () {
    const options = [
      MasterDataOption(code: 'CI', name: "Côte d'Ivoire"),
      MasterDataOption(code: 'CH', name: 'Switzerland'),
      MasterDataOption(code: 'DE', name: 'Germany'),
    ];
    expect(optionsMatching(options, 'COTE').single.code, 'CI');
    expect(optionsMatching(options, 'swi').single.code, 'CH');
    expect(optionsMatching(options, 'de').map((o) => o.code), contains('DE'));
    expect(optionsMatching(options, '').length, 3);
    expect(optionNamed(options, 'ch')?.code, 'CH');
    expect(optionNamed(options, 'Germany · DE')?.code, 'DE');
    expect(optionNamed(options, 'ZZ'), isNull);
  });

  test('the likeliest offer comes first: the code, the name, a word of it, the rest', () {
    const options = [
      MasterDataOption(code: 'CF', name: 'Central African Republic'),
      MasterDataOption(code: 'RE', name: 'Réunion'),
      MasterDataOption(code: 'XA', name: 'Upper Reland'),
      MasterDataOption(code: 'XB', name: 'Greece'),
      MasterDataOption(code: 'XC', name: 'Reland'),
      MasterDataOption(code: 'XD', name: 'Isle (reland)'),
    ];
    expect(optionsMatching(options, 're').map((o) => o.code), ['RE', 'XC', 'CF', 'XD', 'XA', 'XB']);
    expect(optionsMatching(options, 'rÉ').map((o) => o.code).first, 'RE');
    expect(optionsMatching(options, 'reu').single.code, 'RE');
    expect(optionsMatching(options, ' ').map((o) => o.code).first, 'CF', reason: 'all of them, as given');
  });

  testWidgets('opening lists the catalogue; picking stores the ISO code', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      _host(CountryField(textKey: _key, controller: controller)),
    );
    await _tap(tester, find.byKey(_key));
    expect(find.byType(ListTile), findsWidgets, reason: 'the catalogue is listed');
    await _type(tester, 'swi');
    await _tap(tester, find.byKey(const ValueKey('master-data-option-CH')));
    expect(controller.text, 'CH');
    expect(find.text('Switzerland · CH'), findsOneWidget);
  });

  for (final (locale, typed, shown) in [
    (const Locale('en'), 'swi', 'Switzerland · CH'),
    (const Locale('de'), 'sch', 'Schweiz · CH'),
  ]) {
    testWidgets('typing "$typed" finds Switzerland in ${locale.languageCode}', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        _host(
          CountryField(textKey: _key, controller: controller),
          locale: locale,
        ),
      );
      await _type(tester, typed);
      expect(find.text(shown), findsOneWidget);
    });
  }

  testWidgets('a pasted valid code is accepted; an invalid one shows the error', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      _host(CountryField(textKey: _key, controller: controller)),
    );
    await _type(tester, 'fr');
    expect(controller.text, 'FR');
    expect(isKnownOrEmptyCountry(controller.text), isTrue);
    expect(find.text('This is not a valid entry. Pick one from the list.'), findsNothing);
    await _type(tester, 'ZZ');
    expect(controller.text, 'ZZ');
    expect(isKnownOrEmptyCountry(controller.text), isFalse);
    expect(find.text('This is not a valid entry. Pick one from the list.'), findsOneWidget);
  });

  testWidgets('a stored code outside the catalogue is shown with its error', (tester) async {
    final controller = TextEditingController(text: 'XX');
    await tester.pumpWidget(
      _host(CountryField(textKey: _key, controller: controller)),
    );
    expect(find.text('XX'), findsOneWidget);
    expect(find.text('This is not a valid entry. Pick one from the list.'), findsOneWidget);
    expect(controller.text, 'XX');
  });

  testWidgets('the currency field lists the supported currencies', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      _host(CurrencyField(textKey: _key, controller: controller, label: 'Currency')),
    );
    await _type(tester, 'chf');
    expect(controller.text, 'CHF');
    expect(find.byKey(const ValueKey('master-data-option-CHF')), findsOneWidget);
  });

  group('a text typed and not yet left is taken when the form saves', () {
    // The focus stays in the lookup throughout: on a phone, tapping Save
    // does not move it, so the form's save or validation settles the text.
    Future<(GlobalKey<FormState>, List<String>)> pumpInForm(WidgetTester tester) async {
      final form = GlobalKey<FormState>();
      final picked = <String>[];
      await tester.pumpWidget(
        _host(
          Form(
            key: form,
            child: CountryField(
              textKey: _key,
              controller: TextEditingController(),
              onPicked: picked.add,
            ),
          ),
        ),
      );
      return (form, picked);
    }

    testWidgets('saving the form settles a typed code', (tester) async {
      final (form, picked) = await pumpInForm(tester);
      await tester.enterText(find.byKey(_key), 'fr');
      await tester.pump();
      expect(picked, isEmpty, reason: 'still typing, the field has the focus');
      form.currentState!.save();
      expect(picked, ['FR']);
      form.currentState!.save();
      expect(picked, ['FR'], reason: 'a settled code is not reported again');
    });

    testWidgets('validating the form settles a typed code and refuses '
        'nothing itself', (tester) async {
      final (form, picked) = await pumpInForm(tester);
      await tester.enterText(find.byKey(_key), 'Switzerland');
      await tester.pump();
      expect(form.currentState!.validate(), isTrue);
      expect(picked, ['CH']);
    });

    testWidgets('a partial text shows its error once the form checked it, '
        'and nothing is reported', (tester) async {
      final (form, picked) = await pumpInForm(tester);
      await tester.enterText(find.byKey(_key), 'Swi');
      await tester.pump();
      expect(find.text('This is not a valid entry. Pick one from the list.'), findsNothing);
      form.currentState!.save();
      await tester.pump();
      expect(picked, isEmpty);
      expect(find.text('This is not a valid entry. Pick one from the list.'), findsOneWidget);
    });
  });

  group('the keyboard', () {
    /// The country field between two others, over the postal list.
    Future<TextEditingController> pumpBetween(WidgetTester tester, {Locale locale = const Locale('en')}) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              const TextField(key: _before),
              CountryField(textKey: _key, controller: controller, list: CountryList.postal),
              const TextField(key: _next),
            ],
          ),
          locale: locale,
        ),
      );
      return controller;
    }

    testWidgets('FR marks France, Tab takes it and moves on', (tester) async {
      final controller = await pumpBetween(tester);
      await _type(tester, 'FR');
      expect(_firstOffer(tester), 'France · FR');
      await _press(tester, LogicalKeyboardKey.tab);
      expect(controller.text, 'FR');
      expect(_shown(tester), 'France · FR');
      expect(find.byType(ListTile), findsNothing);
      expect(_hasFocus(tester, _next), isTrue);
    });

    testWidgets('Enter takes the marked entry too, and the form behind never sees it', (tester) async {
      final seen = <LogicalKeyboardKey>[];
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Focus(
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent) seen.add(event.logicalKey);
              return KeyEventResult.ignored;
            },
            child: Column(
              children: [
                CountryField(textKey: _key, controller: controller),
                const TextField(key: _next),
              ],
            ),
          ),
        ),
      );
      await _type(tester, 'swi');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(controller.text, 'CH');
      expect(find.byType(ListTile), findsNothing);
      expect(_hasFocus(tester, _next), isTrue);
      expect(seen, isEmpty);
    });

    testWidgets('the arrows move the mark, and typing starts it again', (tester) async {
      final controller = await pumpBetween(tester);
      await _type(tester, 'united');
      expect(_marked(tester), isNull, reason: 'without a keyboard no entry is marked on the screen');
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(_marked(tester), 'United Kingdom · GB');
      await _type(tester, 'united s');
      expect(_marked(tester), 'United States · US');
      await _press(tester, LogicalKeyboardKey.tab);
      expect(controller.text, 'US');
    });

    testWidgets('an entry marked far down the list is scrolled into view', (tester) async {
      final controller = await pumpBetween(tester);
      await _tap(tester, find.byKey(_key));
      await _press(tester, LogicalKeyboardKey.arrowDown);
      final first = _marked(tester);
      for (var i = 0; i < 3; i++) {
        await _press(tester, LogicalKeyboardKey.pageDown);
      }
      final marked = find.byWidgetPredicate((w) => w is ListTile && w.selected);
      expect(_marked(tester), isNot(first));
      expect(marked.hitTestable(), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(controller.text, isNotEmpty);
    });

    testWidgets('Tab through an empty field or a settled one changes nothing', (tester) async {
      final controller = await pumpBetween(tester);
      await _tap(tester, find.byKey(_key));
      await _press(tester, LogicalKeyboardKey.tab);
      expect(controller.text, '');
      expect(_hasFocus(tester, _next), isTrue);

      controller.text = 'FR';
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(_key));
      await _press(tester, LogicalKeyboardKey.tab);
      expect(controller.text, 'FR');
      expect(_shown(tester), 'France · FR');
      expect(_hasFocus(tester, _next), isTrue);
    });

    testWidgets('a form that asks before it takes the country gets the person back in the next field', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              children: [
                CountryField(
                  textKey: _key,
                  controller: controller,
                  onPicked: (code) => showDialog<void>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: Text('Change to $code?'),
                      actions: [
                        TextButton(
                          key: const ValueKey('answer-test'),
                          onPressed: () => Navigator.of(dialog).pop(),
                          child: const Text('Yes'),
                        ),
                      ],
                    ),
                  ),
                ),
                const TextField(key: _next),
              ],
            ),
          ),
        ),
      );
      await _type(tester, 'fr');
      await _press(tester, LogicalKeyboardKey.tab);
      expect(find.text('Change to FR?'), findsOneWidget);
      expect(_hasFocus(tester, _next), isFalse, reason: 'the question has the keyboard');
      await _tap(tester, find.byKey(const ValueKey('answer-test')));
      expect(_hasFocus(tester, _next), isTrue);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('Shift+Tab goes back and takes nothing', (tester) async {
      final controller = await pumpBetween(tester);
      await _type(tester, 'Franc');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await _press(tester, LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(controller.text, 'Franc');
      expect(_shown(tester), 'Franc');
      expect(_hasFocus(tester, _before), isTrue);
    });

    testWidgets('Escape closes the list and keeps the text; the next one closes the dialog', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              key: _before,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(content: CountryField(textKey: _key, controller: controller)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await _tap(tester, find.byKey(_before));
      await _type(tester, 'Franc');
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ListTile), findsNothing);
      expect(_shown(tester), 'Franc');
      expect(_hasFocus(tester, _key), isTrue);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(_key), findsNothing);
    });

    testWidgets('what the field holds is reported once it rests, never while it is typed', (tester) async {
      final settled = <String>[];
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              CountryField(textKey: _key, controller: controller, onSettled: settled.add),
              const TextField(key: _next),
            ],
          ),
        ),
      );
      // the open list covers the next field: the focus is moved without a touch
      Future<void> leave() async {
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
      }

      for (final text in ['I', 'It', 'Ita', 'Ital']) {
        await _type(tester, text);
      }
      expect(settled, isEmpty);
      await _press(tester, LogicalKeyboardKey.tab);
      expect(settled, ['IT']);
      await _type(tester, 'Fr');
      await _type(tester, 'Fra');
      await leave();
      expect(settled, ['IT', 'Fra'], reason: 'left with a text that names no country');
      await _type(tester, '');
      await leave();
      expect(settled, ['IT', 'Fra', '']);
      controller.text = 'DE';
      expect(settled.last, 'DE', reason: 'the form wrote it');
    });

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('two letters mark the right country first in ${locale.languageCode}', (tester) async {
        final controller = await pumpBetween(tester, locale: locale);
        for (final code in ['FR', 'DE', 'IT', 'ES', 'GB']) {
          await _type(tester, code);
          expect(_firstOffer(tester), endsWith(' · $code'));
          expect(controller.text, code);
        }
      });
    }
  });

  for (final keyboard in [0.0, 300.0]) {
    testWidgets('the list opens where there is more room and leaves Save under the field free '
        '(${keyboard == 0 ? 'no keyboard' : 'above the keyboard'})', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1
        ..viewInsets = FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.reset);
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var saved = 0;
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              const Spacer(),
              CountryField(textKey: _key, controller: controller),
              TextButton(key: _next, onPressed: () => saved++, child: const Text('Save')),
            ],
          ),
        ),
      );
      await _tap(tester, find.byKey(_key));
      expect(tester.getRect(find.byType(ListTile).first).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(find.byType(ListView)).bottom, lessThanOrEqualTo(tester.getRect(find.byKey(_key)).top));
      // one entry left: it stands right above the field, not at the top of the window
      await _type(tester, 'Portug');
      expect(
        tester.getRect(find.byType(ListView)).bottom,
        moreOrLessEquals(tester.getRect(find.byKey(_key)).top, epsilon: 1),
      );
      await _tap(tester, find.byKey(_next));
      expect(saved, 1);
    });
  }

  testWidgets('the open list goes with its field when it is scrolled away, and comes back with it', (tester) async {
    final controller = TextEditingController();
    final scroll = ScrollController();
    addTearDown(controller.dispose);
    addTearDown(scroll.dispose);
    var saved = 0;
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    const SizedBox(height: 300),
                    CountryField(textKey: _key, controller: controller),
                    const SizedBox(height: 1200),
                  ],
                ),
              ),
            ),
            TextButton(key: _next, onPressed: () => saved++, child: const Text('Save')),
          ],
        ),
      ),
    );
    await _type(tester, 'Fr');
    expect(find.byType(ListTile), findsWidgets);
    scroll.jumpTo(900);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsWidgets);
    scroll.jumpTo(900);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(_next));
    expect(saved, 1);
  });

  testWidgets('no overflow at 320 px', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = TextEditingController(text: 'CH');
    await tester.pumpWidget(
      _host(CountryField(textKey: _key, controller: controller)),
    );
    await tester.tap(find.byKey(_key));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
