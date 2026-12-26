// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The note about a value somebody else changed: its sentence and its two buttons, under the field or above the form, read
// out and focused when it appears.
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/ui/moved_value_words.dart';
import 'package:deskilo/core/ui/moved_values.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _price = MovedValue(column: 'price_cents', seen: 450, now: 480, changedAt: DateTime.utc(2026, 12, 5, 9), changedBy: 'Ada');
const _name = MovedValue(column: 'name', seen: 'Coffee', now: 'Espresso');
const _level = MovedValue(column: 'level', now: 'B2');

/// The words of the item forms in the language of [context].
MovedValueWords _words(BuildContext context, MovedValue value) => itemMovedValueWords(
  AppLocalizations.of(context)!, AppFormat.fallback, value,
  currency: 'EUR', labels: (field: 'Level', seen: null, now: null));

/// A form with a name and a price, and how often it was saved again.
class _Form {
  final name = TextEditingController(text: 'Tea');
  final price = TextEditingController(text: '5.00');
  int saves = 0;
  late final values = MovedValues(
    put: (v) => v.column == 'price_cents' ? price.text = '${v.now}' : name.text = '${v.now}',
    again: () => saves++,
  );

  /// Pumps the form in [locale] at [width].
  Future<void> pump(WidgetTester tester, {String locale = 'en', double width = 390, double scale = 1}) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Builder(builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: SingleChildScrollView(child: MovedValuesScope(
          values: values,
          words: (v) => _words(context, v),
          child: Column(children: [
            MovedValuePlace(columns: const {'name'}, child: TextField(key: const ValueKey('name'), controller: name)),
            MovedValuePlace(columns: const {'price_cents'}, child: TextField(key: const ValueKey('price'), controller: price)),
          ]),
        )),
      ))),
    ));
  }
}

void main() {
  testWidgets('the note says what is stored now, what was seen, who and when, and the field has the focus', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.values.refused([_price]);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('The price is €4.80 now, you saw €4.50. Changed by Ada on'), findsOneWidget);
    expect(find.text('Take €4.80'), findsOneWidget);
    expect(tester.widget<EditableText>(find.descendant(of: find.byKey(const ValueKey('price')), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
    expect(tester.takeAnnouncements().single.message, startsWith('The price is €4.80 now'));
  });

  testWidgets('taking puts the value into the field and leaves the rest; nothing is saved by it', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.values.refused([_price]);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('moved-take-price_cents')));
    await tester.pump();
    expect((form.price.text, form.name.text, form.saves), ('480', 'Tea', 0));
    expect(form.values.told, {'price_cents': 480});
    expect(form.values.left, isEmpty, reason: 'the field is there and may be changed again');
    expect(find.byKey(const ValueKey('moved-price_cents')), findsNothing);
  });

  testWidgets('keeping saves again only when no other value is open', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.values.refused([_name, _price]);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('moved-keep-name')));
    await tester.pump();
    expect(form.saves, 0);
    await tester.tap(find.byKey(const ValueKey('moved-keep-price_cents')));
    expect((form.saves, form.name.text, form.price.text), (1, 'Tea', '5.00'));
    expect(form.values.told, {'name': 'Espresso', 'price_cents': 480});
  });

  testWidgets('a value without a field is named above the form, and once taken it is left alone', (tester) async {
    final form = _Form();
    await form.pump(tester);
    form.values.refused([_level]);
    await tester.pump();
    expect(find.text('Somebody else changed this in the meantime'), findsOneWidget);
    expect(find.text('“Level” is B2 now, you saw empty.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('moved-take-level')));
    await tester.pump();
    expect(form.values.left, {'level'});
  });

  testWidgets('a note moves with its field: above the form while the field is folded away, under it again after', (tester) async {
    final values = MovedValues(put: (_) {}, again: () {});
    addTearDown(values.dispose);
    late StateSetter set;
    var folded = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Builder(builder: (context) => MovedValuesScope(
        values: values,
        words: (v) => _words(context, v),
        child: StatefulBuilder(builder: (context, setState) {
          set = setState;
          return folded ? const SizedBox() : const MovedValuePlace(columns: {'name'}, child: TextField());
        }),
      ))),
    ));
    values.refused([_name]);
    await tester.pumpAndSettle();
    for (final fold in [true, false]) {
      set(() => folded = fold);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('moved-name')), findsOneWidget, reason: 'folded: $fold');
      expect(find.text('Somebody else changed this in the meantime'), fold ? findsOneWidget : findsNothing);
    }
  });

  for (final locale in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('in $locale nothing overflows at 390 px with larger text, nor at 768 and 1440 px', (tester) async {
      for (final width in [390.0, 768.0, 1440.0]) {
        final form = _Form();
        await form.pump(tester, locale: locale, width: width, scale: 1.3);
        form.values.refused([_name, _price, _level]);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(TextButton), findsNWidgets(6));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
