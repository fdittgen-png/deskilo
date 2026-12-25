// SPDX-License-Identifier: AGPL-3.0-or-later
// #4512 — Master data › Expense categories on a phone and on a desk: the four a business starts with read in the app's words
// (the retired scheduled one in its own section); one is added through its sheet, renamed, put in order, retired and brought back; a
// name is required and an active name is kept once; the server's refusal is said, never silent.
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/screens/expense_categories_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// A phone's width, high enough that every category is on the screen: the list builds only the rows it shows.
const _phone = Size(390, 1200);

Future<InMemoryExpenseCategories> _pump(WidgetTester tester, Size size, {bool chargesVat = false}) async {
  final repo = InMemoryExpenseCategories();
  await pumpApp(
    tester,
    const ExpenseCategoriesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      expenseCategoryRepositoryProvider.overrideWithValue(repo),
      businessChargesVatProvider.overrideWithValue(chargesVat),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _name(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(of: find.byKey(const ValueKey('expense-category-name')), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

/// Types [text] into the entry [key] of the open sheet.
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);
  await tester.pump();
}

Future<ExpenseCategory> _category(InMemoryExpenseCategories repo, String code) async =>
    (await repo.categories('ws-1')).firstWhere((c) => c.code == code);

void main() {
  testWidgets('a business without VAT is asked for none, and what a category holds stays', (tester) async {
    final repo = await _pump(tester, _phone);
    final made = await repo.save('ws-1', label: 'Fuel', vat: (ratePercent: 20, deductiblePercent: 80), requestId: 'r');
    await _tap(tester, const ValueKey('expense-category-add'));
    expect(find.byKey(const ValueKey('expense-category-vat-rate')), findsNothing);
    await _name(tester, 'Cleaning');
    await _tap(tester, const ValueKey('expense-category-save'));
    await tester.tap(find.text('Fuel'));
    await tester.pumpAndSettle();
    await _name(tester, 'Diesel');
    await _tap(tester, const ValueKey('expense-category-save'));
    final after = await _category(repo, made.code);
    expect((after.label, after.vatRatePercent, after.deductiblePercent), ('Diesel', 20.0, 80.0));
  });

  for (final (name, size) in [('phone', _phone), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a category keeps its usual VAT: a percent out of range is refused under its field, then saved', (tester) async {
        final repo = await _pump(tester, size, chargesVat: true);
        await _tap(tester, const ValueKey('expense-category-add'));
        await _name(tester, 'Fuel');
        await _type(tester, 'expense-category-vat-rate', '120');
        await _type(tester, 'expense-category-deductible', '101');
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Enter a rate between 0 and 100.'), findsOneWidget);
        expect(find.text('Enter a share between 0 and 100.'), findsOneWidget);
        expect((await repo.categories('ws-1')).where((c) => c.label == 'Fuel'), isEmpty);

        await _type(tester, 'expense-category-vat-rate', '20');
        await _type(tester, 'expense-category-deductible', '80.5');
        await _tap(tester, const ValueKey('expense-category-save'));
        final fuel = (await repo.categories('ws-1')).singleWhere((c) => c.label == 'Fuel');
        expect((fuel.vatRatePercent, fuel.deductiblePercent), (20.0, 80.5));

        // opened again it shows both; an emptied one is taken off
        await tester.tap(find.text('Fuel'));
        await tester.pumpAndSettle();
        expect(find.text('80.5'), findsOneWidget);
        await _type(tester, 'expense-category-vat-rate', '');
        await _tap(tester, const ValueKey('expense-category-save'));
        final after = await _category(repo, fuel.code);
        expect((after.vatRatePercent, after.deductiblePercent), (null, 80.5));
        expect(tester.takeException(), isNull);
      });

      testWidgets('a business starts with six categories in the app\'s words, and scheduled retired', (tester) async {
        await _pump(tester, size);
        for (final words in ['Coffee & kitchen', 'Supplies', 'Equipment', 'Rent', 'Subscriptions', 'Other']) {
          expect(find.text(words), findsOneWidget);
        }
        // #4795 -- the retired ones after those in use, marked, with a chip of their own
        expect(find.byKey(const ValueKey('records-chip-retired')), findsOneWidget);
        expect(find.text('Retired'), findsWidgets);
        expect(find.text('Scheduled expenses'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('one is added through its sheet, and a name already taken is said', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('expense-category-add'));
        await _name(tester, 'Cleaning');
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Cleaning'), findsOneWidget);
        expect((await repo.categories('ws-1')).where((c) => c.label == 'Cleaning'), hasLength(1));

        await _tap(tester, const ValueKey('expense-category-add'));
        await _name(tester, ' cleaning ');
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Another active category already has this name.'), findsOneWidget);
        expect((await repo.categories('ws-1')).where((c) => c.label.toLowerCase() == 'cleaning'), hasLength(1));
      });

      testWidgets('a new category needs a name', (tester) async {
        await _pump(tester, size);
        await _tap(tester, const ValueKey('expense-category-add'));
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Give the category a name.'), findsWidgets);
      });

      testWidgets('a built-in category is renamed, and an empty name gives the app\'s words back', (tester) async {
        final repo = await _pump(tester, size);
        final coffee = await _category(repo, 'coffee');
        await _tap(tester, ValueKey('expense-category-open-${coffee.id}'));
        await _name(tester, 'Tea and coffee');
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Tea and coffee'), findsOneWidget);
        expect(find.text('Coffee & kitchen'), findsNothing);

        await _tap(tester, ValueKey('expense-category-open-${coffee.id}'));
        await _name(tester, '');
        await _tap(tester, const ValueKey('expense-category-save'));
        expect(find.text('Coffee & kitchen'), findsOneWidget);
      });

      testWidgets('one is put in order, retired and brought back', (tester) async {
        final repo = await _pump(tester, size);
        final other = await _category(repo, 'other');
        await tapRowAction(tester, 'expense-category', 'up', other.id);
        final order = [for (final c in await repo.categories('ws-1')) if (!c.retired) c.code];
        expect(order, ['coffee', 'supplies', 'equipment', 'rent', 'subscriptions', 'other', 'bank_charges']);

        await tapRowAction(tester, 'expense-category', 'retire', other.id);
        expect((await _category(repo, 'other')).retired, isTrue);
        expect(await rowOffers(tester, 'expense-category', 'restore', other.id), isTrue);

        await tapRowAction(tester, 'expense-category', 'restore', other.id);
        expect((await _category(repo, 'other')).retired, isFalse);
        expect(await rowOffers(tester, 'expense-category', 'restore', other.id), isFalse);
      });
    });
  }
}
