// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4530 (STK-08) -- the till categories: a code made from a name as the server makes it, a name the list has once, an
// archived category offered only where it is held; on Master data a category is added by its name, moved in the till's
// order and archived; the till's chips follow the list's order and names.
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_category.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_categories_screen.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Future<DemoTillDrawer> _open(WidgetTester tester, Size size) async {
  final drawer = DemoTillDrawer();
  await pumpApp(
    tester,
    const TillCategoriesScreen(workspaceId: 'ws-1'),
    size: size,
    overrides: [tillDrawerPortProvider.overrideWithValue(drawer)],
  );
  await _settle(tester);
  return drawer;
}

/// The names of the rows, top to bottom: a phone's cards or the desk's table rows (#4795 slice 8).
List<String> _rows(WidgetTester tester) => [
  for (final e in find
      .byWidgetPredicate((w) => '${w.key}'.contains('till-category-row-'))
      .evaluate())
    tester
        .widgetList<Text>(find.descendant(of: find.byWidget(e.widget), matching: find.byType(Text)))
        .first
        .data!,
];

void main() {
  group('the rules', () {
    test('a code is made from the name as the server makes it, and numbered where the business has it', () {
      expect(tillCategoryCodeOf('Hot-drinks!'), 'hot_drinks');
      expect(
        tillCategoryCodeOf('Hot drinks', taken: {'hot_drinks'}),
        'hot_drinks_2',
      );
      expect(
        tillCategoryCodeOf('Hot drinks', taken: {'hot_drinks', 'hot_drinks_2'}),
        'hot_drinks_3',
      );
      expect(tillCategoryCodeOf('  ---  '), 'category');
      expect(tillCategoryCodeOf('x' * 50).length, 36);
    });

    test('a name is needed, at most 40 long, and once among the active categories whatever its case', () {
      const list = [
        TillCategory(code: 'coffee', name: 'Coffee'),
        TillCategory(code: 'old', name: 'Old', archived: true),
      ];
      expect(checkTillCategory(name: ' ', others: list), {
        TillCategoryProblem.nameMissing,
      });
      expect(checkTillCategory(name: 'x' * 41, others: list), {
        TillCategoryProblem.nameTooLong,
      });
      expect(checkTillCategory(name: 'COFFEE', others: list), {
        TillCategoryProblem.nameTaken,
      });
      expect(
        checkTillCategory(name: 'Coffee', code: 'coffee', others: list),
        isEmpty,
        reason: 'a rename keeps its own name',
      );
      expect(
        checkTillCategory(name: 'old', others: list),
        isEmpty,
        reason: 'an archived category does not hold its name',
      );
    });

    test('an archived category is offered only to the group or item that holds it, in the list\'s order', () {
      const list = [
        TillCategory(code: 'gifts', name: 'Gifts', position: 30),
        TillCategory(code: 'old', name: 'Old', position: 5, archived: true),
        TillCategory(code: 'coffee', name: 'Coffee', position: 10),
      ];
      expect(
        [for (final c in tillCategoriesOffered(list)) c.code],
        ['coffee', 'gifts'],
      );
      expect(
        [for (final c in tillCategoriesOffered(list, held: 'old')) c.code],
        ['old', 'coffee', 'gifts'],
      );
    });
  });

  testWidgets(
    'the till\'s chips follow the list\'s order; a category the list does not order comes last',
    (tester) async {
      await pumpApp(
        tester,
        Scaffold(
        body: TillKeys(
          nothing: const SizedBox.shrink(),
          items: const AsyncValue.data([
            TillKey(
              id: 'a',
              name: 'Mug',
              unit: 'piece',
              category: 'Gifts',
              categoryOrder: 30,
            ),
            TillKey(
              id: 'b',
              name: 'Beans',
              unit: 'kg',
              category: 'Coffee',
              categoryOrder: 10,
            ),
            TillKey(
              id: 'c',
              name: 'Old thing',
              unit: 'piece',
              category: 'Attic',
            ),
            TillKey(
              id: 'd',
              name: 'Milk',
              unit: 'l',
              category: 'Fresh',
              categoryOrder: 20,
            ),
          ]),
          onTap: (_) {},
        ),
      ),
      size: const Size(1280, 900),
      );
      await _settle(tester);
      final chips = [
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          (c.label as Text).data,
      ];
      expect(chips, [_en.tillCategoryAll, 'Coffee', 'Fresh', 'Gifts', 'Attic']);
    },
  );

  for (final (label, size) in const [
    ('phone', Size(390, 844)),
    ('desk', Size(1280, 900)),
  ]) {
    group('on Master data at a $label', () {
      testWidgets('the categories are listed in the till\'s order', (
        tester,
      ) async {
        await _open(tester, size);
        expect(_rows(tester), ['Coffee', 'Fresh', 'Gifts']);
      });

      testWidgets(
        'a category is added by its name; none, or one the list has, is said under the field',
        (tester) async {
          final drawer = await _open(tester, size);
          await _tap(tester, 'till-category-add');
          await _tap(tester, 'till-category-save');
          expect(find.text(_en.tillCategoriesNameMissing), findsOneWidget);
          await tester.enterText(
            find.byKey(const ValueKey('till-category-name')),
            'fresh',
          );
          await _tap(tester, 'till-category-save');
          expect(find.text(_en.tillCategoriesNameTaken), findsOneWidget);
          await tester.enterText(
            find.byKey(const ValueKey('till-category-name')),
            'Hot drinks',
          );
          await _tap(tester, 'till-category-save');
          expect(find.text(_en.tillCategoriesSaved), findsOneWidget);
          expect(_rows(tester).last, 'Hot drinks');
          expect((await drawer.tillCategories('ws-1')).last.code, 'hot_drinks');
        },
      );

      testWidgets(
        'a category moved up takes its neighbour\'s place in the till\'s order',
        (tester) async {
          final drawer = await _open(tester, size);
          expect(
            tester
                .widget<IconButton>(
                  find.byKey(const ValueKey('till-category-up-coffee')),
                )
                .onPressed,
            isNull,
            reason: 'the first cannot move up',
          );
          await _tap(tester, 'till-category-up-gifts');
          expect(_rows(tester), ['Coffee', 'Gifts', 'Fresh']);
          expect(
            [for (final c in await drawer.tillCategories('ws-1')) c.code],
            ['coffee', 'gifts', 'fresh'],
          );
        },
      );

      testWidgets('an archived category is named so and is no longer offered', (
        tester,
      ) async {
        final drawer = await _open(tester, size);
        await _tap(tester, 'till-category-row-gifts');
        await _tap(tester, 'till-category-archived');
        await _tap(tester, 'till-category-save');
        expect(
          find.text(_en.tillCategoriesArchivedName('Gifts')),
          findsOneWidget,
        );
        expect(
          [
            for (final c in tillCategoriesOffered(
              await drawer.tillCategories('ws-1'),
            ))
              c.code,
          ],
          ['coffee', 'fresh'],
        );
      });
    });
  }
}
