// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card "Made of" on an item's page and its form, on a phone and at the desk: what a person writes stands on the page,
// what the server refuses is said in words at its line, and nothing typed is lost to another save or a lost answer.
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/realtime/saved_to.dart';
import 'package:deskilo/features/stock/presentation/item_composition_section.dart';
import 'package:deskilo/features/stock/presentation/item_composition_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/stock_items_app.dart';
import 'item_composition_app.dart';

final _en = AppLocalizationsEn();
final _sheetError = find.byKey(const ValueKey('form-sheet-error'));
final _save = find.byKey(const ValueKey('item-composition-save'));
final _readAgain = find.byKey(const ValueKey('item-composition-read-again'));

/// [words] at the field [name] of the form.
Finder _at(String name, String words) => find.descendant(of: compositionField(name), matching: find.text(words));

/// [words] above the buttons of the form.
Finder _above(String words) => find.descendant(of: _sheetError, matching: find.text(words), matchRoot: true);

/// The two components most tests begin with.
final _sugarAndYeast = [part('i-Sugar', '0.2', 'kg', waste: '5'), part('i-Yeast', '3', 'g')];

void main() {
  for (final width in [390.0, 1440.0]) {
    group('at $width px', () {
      testWidgets('what is written down stands on the page, with how many can be made', (tester) async {
        final server = ServerCompositions();
        await openWine(tester, width, server);
        expect(onCard(_en.itemCompositionNone), findsOneWidget);
        expect(tester.widget<HelpDot>(find.descendant(of: compositionCard, matching: find.byType(HelpDot))).anchor, MoneyHelpAnchor.moneyStockComposition);
        await tapItemAction(tester, 'item-composition-edit');
        await choose(tester, 'parts[0].item_id', 'Sugar');
        await typeInto(tester, 'parts[0].quantity', '0.2');
        await typeInto(tester, 'parts[0].waste_percent', '5');
        await tapInForm(tester, 'item-composition-add');
        await choose(tester, 'parts[1].item_id', 'Yeast');
        await choose(tester, 'parts[1].unit', 'g');
        await typeInto(tester, 'parts[1].quantity', '3');
        await saveComposition(tester);
        expect(_save, findsNothing);
        expect(server.sent.single.expected, 0);
        expect(server.sent.single.parts, [
          {'item_id': 'i-Sugar', 'variant_id': null, 'quantity': '0.2', 'unit': 'kg', 'waste_percent': '5'},
          {'item_id': 'i-Yeast', 'variant_id': null, 'quantity': '3', 'unit': 'g', 'waste_percent': '0'},
        ]);
        expect(onCard('Sugar'), findsOneWidget);
        expect(onCard(_en.itemCompositionWasteOnTop('0.2 kg', '5%')), findsOneWidget);
        expect(onCard('Yeast'), findsOneWidget);
        expect(onCard('3 g'), findsOneWidget);
        expect(onCard(_en.itemCompositionEnough('14')), findsOneWidget);
        expect(onCard(_en.itemCompositionNone), findsNothing);
      });

      testWidgets('without the right to see the stock nothing is said about how many', (tester) async {
        await openWine(
          tester,
          width,
          ServerCompositions(seesStock: false)..write(_sugarAndYeast),
          held: const {WorkspacePermission.manageServices},
        );
        expect(onCard('Sugar'), findsOneWidget);
        expect(find.byKey(const ValueKey('item-composition-enough-item')), findsNothing);
        expect(onCard(_en.itemCompositionEnoughUnknown), findsNothing);
        expect(itemAction('item-composition-edit'), findsOneWidget);
      });

      testWidgets('a unit that lost its conversion is said, not a number', (tester) async {
        await openWine(tester, width, ServerCompositions()..write(_sugarAndYeast)..enough = null);
        expect(onCard(_en.itemCompositionEnoughUnknown), findsOneWidget);
        expect(find.textContaining('Enough for'), findsNothing);
      });

      testWidgets('one variant has its own components, the other is made as the whole item', (tester) async {
        final server = ServerCompositions()..write(_sugarAndYeast);
        await openWine(tester, width, server, config: CompositionConfig(wineHasSizes: true));
        expect(onCard(_en.itemCompositionWhole), findsOneWidget);
        expect(onCard(_en.itemCompositionAsItem), findsNWidgets(2));
        await tapItemAction(tester, 'item-composition-edit-i-Wine-Large');
        await choose(tester, 'parts[0].item_id', 'Yeast');
        await typeInto(tester, 'parts[0].quantity', '1.5');
        await saveComposition(tester);
        expect(server.sent.single.variant, 'i-Wine-Large');
        final large = find.byKey(const ValueKey('item-composition-variant-i-Wine-Large'));
        expect(find.descendant(of: large, matching: find.text('1.5 kg')), findsOneWidget);
        expect(find.descendant(of: large, matching: find.text(_en.itemCompositionEnough('14'))), findsOneWidget);
        expect(onCard(_en.itemCompositionAsItem), findsOneWidget);
      });

      testWidgets('the last component taken out: an ordinary item again', (tester) async {
        final server = ServerCompositions()..write([part('i-Sugar', '1', 'kg')]);
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await tapInForm(tester, 'item-composition-remove-0');
        expect(find.text(_en.itemCompositionEmptied), findsOneWidget);
        await saveComposition(tester);
        expect(server.sent.single.parts, isEmpty);
        expect(onCard(_en.itemCompositionNone), findsOneWidget);
        expect(onCard('Sugar'), findsNothing);
      });

      testWidgets('what can be seen without the server is said at its line and not sent', (tester) async {
        final server = ServerCompositions();
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await saveComposition(tester);
        expect(_at('parts[0].item_id', _en.stockReasonCompositionChoose), findsOneWidget);
        await choose(tester, 'parts[0].item_id', 'Cup');
        await typeInto(tester, 'parts[0].quantity', '0');
        await typeInto(tester, 'parts[0].waste_percent', '100');
        await saveComposition(tester);
        expect(_at('parts[0].quantity', _en.stockReasonCompositionQuantity), findsOneWidget);
        expect(_at('parts[0].waste_percent', _en.stockReasonCompositionWaste), findsOneWidget);
        expect(_at('parts[0].variant_id', _en.stockReasonCompositionVariant), findsOneWidget);
        expect(server.sent, isEmpty);
      });

      for (final (field, detail, words) in [
        ('item_id', {'reason': 'composition_inside_itself'}, _en.stockReasonCompositionInsideItself),
        ('unit', {'reason': 'composition_unit_factor'}, _en.stockReasonCompositionUnitFactor),
        ('item_id', {'reason': 'composition_service'}, _en.stockReasonCompositionService),
        ('quantity', {'reason': 'composition_quantity'}, _en.stockReasonCompositionQuantity),
        ('waste_percent', {'reason': 'composition_waste'}, _en.stockReasonCompositionWaste),
        ('item_id', {'reason': 'composition_twice'}, _en.stockReasonCompositionTwice),
        ('item_id', {'reason': 'composition_depth', 'levels': 5}, _en.stockReasonCompositionLevels('5')),
        ('item_id', {'reason': 'item_foreign'}, _en.stockReasonItemForeign),
        ('item_id', {'reason': 'item_not_stocked'}, _en.stockReasonItemNotStocked),
      ]) {
        testWidgets('the server refuses the second line: ${detail['reason']}', (tester) async {
          final server = ServerCompositions()..write(_sugarAndYeast);
          await openWine(tester, width, server);
          await tapItemAction(tester, 'item-composition-edit');
          server.refusal = {...detail, 'field': 'parts[1].$field'};
          await saveComposition(tester);
          expect(_at('parts[1].$field', words), findsOneWidget);
          expect(find.text(words), findsOneWidget);
          expect(typedIn(tester, 'parts[1].quantity'), '3');
          server.refusal = null;
          await saveComposition(tester);
          expect(_save, findsNothing);
        });
      }

      testWidgets('stock of its own stands in the way: said with the quantity, above the buttons', (tester) async {
        final server = ServerCompositions()
          ..refusal = {'field': 'item_id', 'reason': 'composition_has_stock', 'quantity': '12.5', 'unit': 'l'};
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await choose(tester, 'parts[0].item_id', 'Sugar');
        await typeInto(tester, 'parts[0].quantity', '1');
        await saveComposition(tester);
        expect(_above(_en.stockReasonCompositionHeld('12.5 l')), findsOneWidget);
        // who may not see the stock is told the reason, without the quantity
        server.refusal = {'field': 'item_id', 'reason': 'composition_has_stock', 'unit': 'l'};
        await saveComposition(tester);
        expect(_above(_en.stockReasonCompositionHasStock), findsOneWidget);
      });

      testWidgets('the variants of a component could not be read: the refusal is read, and then they are offered', (tester) async {
        final server = ServerCompositions();
        final config = CompositionConfig()..variantsFail = true;
        await openWine(tester, width, server, config: config);
        await tapItemAction(tester, 'item-composition-edit');
        await choose(tester, 'parts[0].item_id', 'Cup');
        await typeInto(tester, 'parts[0].quantity', '1');
        expect(compositionField('parts[0].variant_id'), findsNothing);
        server.refusal = {'field': 'parts[0].variant_id', 'reason': 'variant_required'};
        await saveComposition(tester);
        expect(_at('parts[0].item_id', _en.stockReasonCompositionVariant), findsOneWidget);
        config.variantsFail = false;
        await saveComposition(tester);
        expect(_at('parts[0].variant_id', _en.stockReasonCompositionVariant), findsOneWidget);
        server.refusal = null;
        await choose(tester, 'parts[0].variant_id', 'Large');
        await saveComposition(tester);
        expect(server.sent.last.parts.single['variant_id'], 'i-Cup-Large');
        expect(_save, findsNothing);
      });

      testWidgets('a variant no longer offered stays with the component that was saved with it', (tester) async {
        final server = ServerCompositions()..write([part('i-Cup', '1', 'piece', variant: 'i-Cup-Old', label: 'Medium')]);
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        expect(tester.takeException(), isNull);
        expect(_at('parts[0].variant_id', 'Medium'), findsOneWidget);
        await saveComposition(tester);
        expect(server.sent.single.parts.single['variant_id'], 'i-Cup-Old');
      });

      testWidgets('somebody else saved meanwhile: what was typed stays until theirs is asked for', (tester) async {
        final server = ServerCompositions()..write(_sugarAndYeast);
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await typeInto(tester, 'parts[0].quantity', '7');
        server.write([part('i-Yeast', '9', 'g')]);
        await saveComposition(tester);
        expect(_above(_en.itemCompositionStale), findsOneWidget);
        expect(typedIn(tester, 'parts[0].quantity'), '7');
        await tapInForm(tester, 'item-composition-read-again');
        expect(typedIn(tester, 'parts[0].quantity'), '9');
        expect(compositionField('parts[1].quantity'), findsNothing);
        expect(_sheetError, findsNothing);
        await typeInto(tester, 'parts[0].quantity', '8');
        await saveComposition(tester);
        expect(_save, findsNothing);
        expect(onCard('8 g'), findsOneWidget);
      });

      testWidgets('a lost answer: the same content asks again under its id, and is saved once', (tester) async {
        final server = ServerCompositions()
          ..write(_sugarAndYeast)
          ..lostAnswers = 1;
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await typeInto(tester, 'parts[0].quantity', '7');
        await saveComposition(tester);
        expect(_sheetError, findsOneWidget);
        await saveComposition(tester);
        expect(_save, findsNothing);
        expect({for (final s in server.sent) s.request}, hasLength(1));
        expect(onCard(_en.itemCompositionWasteOnTop('7 kg', '5%')), findsOneWidget);
      });

      testWidgets('a lost answer, then other content: a request of its own, and the first save can be read', (tester) async {
        final server = ServerCompositions()
          ..write(_sugarAndYeast)
          ..lostAnswers = 1;
        await openWine(tester, width, server);
        await tapItemAction(tester, 'item-composition-edit');
        await typeInto(tester, 'parts[0].quantity', '7');
        await saveComposition(tester);
        await typeInto(tester, 'parts[0].quantity', '8');
        await saveComposition(tester);
        expect({for (final s in server.sent) s.request}, hasLength(2));
        expect(_readAgain, findsOneWidget);
        expect(typedIn(tester, 'parts[0].quantity'), '8');
        await tapInForm(tester, 'item-composition-read-again');
        expect(typedIn(tester, 'parts[0].quantity'), '7');
        await typeInto(tester, 'parts[0].quantity', '8');
        await saveComposition(tester);
        expect(_save, findsNothing);
        expect(onCard(_en.itemCompositionWasteOnTop('8 kg', '5%')), findsOneWidget);
      });

      testWidgets('the form answers whether anything was saved', (tester) async {
        final server = ServerCompositions();
        await openWine(tester, width, server);
        final section = tester.widget<ItemCompositionSection>(find.byType(ItemCompositionSection));
        final page = tester.element(find.byType(ItemCompositionSection));

        /// Opens the form of the whole item, as the page does.
        Future<bool> open() => showItemCompositionSheet(
          page,
          workspaceId: section.workspaceId,
          item: section.row,
          target: (variant: null, read: null, fallsBack: false),
          saves: SavedTables(page as WidgetRef, const ['item_compositions']),
        );

        final left = open();
        await settleStock(tester);
        Navigator.of(tester.element(_save)).pop();
        await settleStock(tester);
        expect(await left, isFalse);
        expect(server.sent, isEmpty);

        final saved = open();
        await settleStock(tester);
        await choose(tester, 'parts[0].item_id', 'Sugar');
        await typeInto(tester, 'parts[0].quantity', '1');
        await saveComposition(tester);
        expect(await saved, isTrue);
        expect(server.sent, hasLength(1));
      });

      testWidgets('the read fails: said, and asked again', (tester) async {
        final server = ServerCompositions()
          ..write(_sugarAndYeast)
          ..readFails = true;
        await openWine(tester, width, server);
        expect(find.byKey(const ValueKey('item-composition-failed')), findsOneWidget);
        expect(onCard(_en.itemCompositionNone), findsNothing);
        expect(itemAction('item-composition-edit'), findsNothing);
        server.readFails = false;
        await tapItemAction(tester, 'item-composition-retry');
        expect(onCard('Sugar'), findsOneWidget);
      });

      testWidgets('who may only see the stock reads the components and has no button', (tester) async {
        await openWine(
          tester,
          width,
          ServerCompositions()..write(_sugarAndYeast),
          config: CompositionConfig(wineHasSizes: true),
          held: const {WorkspacePermission.viewStock},
        );
        expect(onCard('Sugar'), findsOneWidget);
        expect(onCard(_en.itemCompositionEnough('14')), findsOneWidget);
        expect(find.text(_en.itemCompositionEdit), findsNothing);
      });

      testWidgets('switched off: no card', (tester) async {
        await openWine(tester, width, ServerCompositions()..write(_sugarAndYeast), switchedOn: false);
        expect(find.byKey(const ValueKey('stock-item-sections-i-Wine')), findsOneWidget);
        expect(compositionCard, findsNothing);
      });
    });
  }
}
