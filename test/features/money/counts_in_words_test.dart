// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A number on a page stands before a word in the number it asks for: one day is left, not "1 days"; the till has 36 pieces
// in stock, not "36 piece". The words are the reader's language's own, a half day counts as the language counts it (German
// "0,5 Tage", French "0,5 jour"), and a unit without a plural of its own (kg) stays as it is. Checked in the five languages
// at a phone and at a desk width.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/counter_till.dart' show TillKey;
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/engagements/engagement_text.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:deskilo/features/money/presentation/widgets/bill_view_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A month with [cap] and [used] half days.
Statement _month({required int cap, required int used}) => Statement(
  period: '2026-07',
  subscriptionPct: 50,
  feeCents: 25000,
  includedHalfDays: cap,
  openDays: 22,
  usedHalfDays: used,
  extraHalfDays: 0,
  overageCents: 0,
  creditsCents: 0,
  balanceCents: 25000,
  remainingHalfDays: cap - used,
);

/// What the page says, in one text with plain spaces.
String _said(WidgetTester tester) =>
    [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data ?? ''].join('\n').replaceAll(RegExp('[\u00a0\u202f]'), ' ');

/// [child] read by somebody whose words and numbers are of [language].
Future<void> _read(WidgetTester tester, Widget child, {required Size size, required String language}) async {
  final format = AppFormat(locale: language, currencyCode: 'EUR');
  await pumpApp(
    tester,
    child,
    size: size,
    locale: Locale(language),
    overrides: [
      ...standardTestOverrides(pinFormats: false),
      appFormatProvider.overrideWithValue(format),
      personalFormatProvider.overrideWithValue(format),
    ],
  );
  await tester.pumpAndSettle();
}

/// The days of a subscription by language: half a day left of one, one of three, two of three.
const _days = {
  'en': (['0.5 of 1 day used', '0.5 days left'], ['2 of 3 days used', '1 day left'], '2 days left'),
  'de': (['0,5 von 1 Tag genutzt', 'Noch 0,5 Tage'], ['2 von 3 Tagen genutzt', 'Noch 1 Tag'], 'Noch 2 Tage'),
  'fr': (['0,5 sur 1 jour utilisé', '0,5 jour restant'], ['2 sur 3 jours utilisés', '1 jour restant'], '2 jours restants'),
  'es': (['0,5 de 1 día usado', '0,5 días restantes'], ['2 de 3 días usados', '1 día restante'], '2 días restantes'),
  'it': (['0,5 di 1 giorno usato', '0,5 giorni rimasti'], ['2 di 3 giorni usati', '1 giorno rimasto'], '2 giorni rimasti'),
};

/// A piece and several, by language.
const _pieces = {
  'en': ('1 piece', '36 pieces'),
  'de': ('1 Stück', '36 Stück'),
  'fr': ('1 pièce', '36 pièces'),
  'es': ('1 pieza', '36 piezas'),
  'it': ('1 pezzo', '36 pezzi'),
};

/// The last two days of three and none, by language, as the card says them while it stays open.
const _countdown = {
  'en': ['2 days left', '1 day left', '0 days left'],
  'de': ['Noch 2 Tage', 'Noch 1 Tag', 'Noch 0 Tage'],
  'fr': ['2 jours restants', '1 jour restant', '0 jour restant'],
  'es': ['2 días restantes', '1 día restante', '0 días restantes'],
  'it': ['2 giorni rimasti', '1 giorno rimasto', '0 giorni rimasti'],
};

void main() {
  testWidgets('a card that stays open follows the days and the language, on the page and read out', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final MapEntry(key: language, value: said) in _countdown.entries) {
      for (final (used, text) in [(2, said[0]), (4, said[1]), (6, said[2])]) {
        await _read(tester, BillEntitlementCard(statement: _month(cap: 6, used: used), money: (cents) => '$cents'), size: const Size(390, 844), language: language);
        final shown = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll(RegExp('[\u00a0\u202f]'), ' ') == text);
        expect(shown, findsOneWidget, reason: '$language, $used half days used: ${_said(tester)}');
        expect(tester.getSemantics(shown).label.replaceAll(RegExp('[\u00a0\u202f]'), ' '), contains(text));
      }
    }
    semantics.dispose();
  });

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final MapEntry(key: language, value: (half, one, two)) in _days.entries) {
      testWidgets('the days of a subscription at ${size.width.toInt()} px in $language', (tester) async {
        Future<String> card(Statement statement) async {
          await _read(tester, BillEntitlementCard(statement: statement, money: (cents) => '$cents'), size: size, language: language);
          return _said(tester);
        }

        final halfADay = await card(_month(cap: 2, used: 1));
        for (final text in half) {
          expect(halfADay.split('\n'), contains(text));
        }
        final oneLeft = await card(_month(cap: 6, used: 4));
        for (final text in one) {
          expect(oneLeft.split('\n'), contains(text));
        }
        expect((await card(_month(cap: 6, used: 2))).split('\n'), contains(two));
        expect(tester.takeException(), isNull);
      });

      testWidgets('pieces at the till and in an engagement at ${size.width.toInt()} px in $language', (tester) async {
        final (piece, pieces) = _pieces[language]!;
        await _read(
          tester,
          Builder(
            builder: (context) => Column(
              children: [
                tillKeyLabel(context, const TillKey(id: 'one', name: 'Lamp', unit: 'piece', inStock: '1')),
                tillKeyLabel(context, const TillKey(id: 'many', name: 'Mugs', unit: 'piece', inStock: '36')),
                tillKeyLabel(context, const TillKey(id: 'weight', name: 'Beans', unit: 'kg', inStock: '2.5')),
                for (final (key, quantity, unit) in [('one', '1', 'piece'), ('many', '36', 'piece'), ('weight', '2.5', 'kg'), ('bare', '3', '')])
                  Text(engagementQuantity(context, FulfilmentScope(description: 'Chairs', quantity: quantity, unit: unit)), key: ValueKey('engagement-$key')),
              ],
            ),
          ),
          size: size,
          language: language,
        );
        final decimal = language == 'en' ? '.' : ',';
        String at(String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!.replaceAll(RegExp('[\u00a0\u202f]'), ' ');
        expect(at('till-key-stock-one'), matches(RegExp('${RegExp.escape(piece)}(?!\\p{L})', unicode: true)));
        expect(at('till-key-stock-many'), matches(RegExp('${RegExp.escape(pieces)}(?!\\p{L})', unicode: true)));
        expect(at('till-key-stock-weight'), contains('2${decimal}5 kg'));
        expect(at('engagement-one'), piece);
        expect(at('engagement-many'), pieces);
        expect(at('engagement-weight'), '2${decimal}5 kg');
        expect(at('engagement-bare'), '3', reason: 'no unit, no empty space');
      });
    }
  }
}
