// SPDX-License-Identifier: AGPL-3.0-or-later
// #4529 — Master data › Service categories on a phone and on a desk: a business starts with none; one is added through its sheet,
// renamed, put in order, retired and brought back; a name is required and an active name is kept once; the refusal is said.
import 'package:deskilo/features/money/presentation/screens/service_categories_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/service_category_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/service_category_providers.dart';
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

Future<InMemoryServiceCategories> _pump(WidgetTester tester, Size size) async {
  final repo = InMemoryServiceCategories();
  await pumpApp(
    tester,
    const ServiceCategoriesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      serviceCategoryRepositoryProvider.overrideWithValue(repo),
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
    find.descendant(of: find.byKey(const ValueKey('service-category-name')), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

Future<void> _add(WidgetTester tester, String name) async {
  await _tap(tester, const ValueKey('service-category-add'));
  await _name(tester, name);
  await _tap(tester, const ValueKey('service-category-save'));
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business starts with none', (tester) async {
        await _pump(tester, size);
        expect(find.byKey(const ValueKey('service-categories-none')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('one is added through its sheet, and a name already taken is said', (tester) async {
        final repo = await _pump(tester, size);
        await _add(tester, 'Massages');
        expect(find.text('Massages'), findsOneWidget);
        expect((await repo.categories('ws-1')).where((c) => c.label == 'Massages'), hasLength(1));

        await _add(tester, ' massages ');
        expect(find.text('Another active category already has this name.'), findsOneWidget);
        expect((await repo.categories('ws-1')).where((c) => c.label.toLowerCase() == 'massages'), hasLength(1));
      });

      testWidgets('a new category needs a name', (tester) async {
        await _pump(tester, size);
        await _tap(tester, const ValueKey('service-category-add'));
        await _tap(tester, const ValueKey('service-category-save'));
        expect(find.text('Give the category a name.'), findsWidgets);
      });

      testWidgets('its form opens from any other page too and says whether one was saved', (tester) async {
        final repo = InMemoryServiceCategories();
        final saved = <bool>[];
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => saved.add(await openServiceCategorySheet(context, 'ws-1', null)),
                child: const Text('open'),
              ),
            ),
          ),
          size: size,
          overrides: [serviceCategoryRepositoryProvider.overrideWithValue(repo)],
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await _name(tester, 'Massages');
        await _tap(tester, const ValueKey('service-category-save'));
        expect(saved, [true]);
        expect([for (final c in await repo.categories('ws-1')) c.label], ['Massages']);
      });

      testWidgets('one is renamed, put in order, retired and brought back', (tester) async {
        final repo = await _pump(tester, size);
        await _add(tester, 'Rooms');
        await _add(tester, 'Massages');
        final massages = (await repo.categories('ws-1')).firstWhere((c) => c.label == 'Massages');

        await _tap(tester, ValueKey('service-category-open-${massages.id}'));
        await _name(tester, 'Body work');
        await _tap(tester, const ValueKey('service-category-save'));
        expect(find.text('Body work'), findsOneWidget);

        await tapRowAction(tester, 'service-category', 'up', massages.id);
        expect([for (final c in await repo.categories('ws-1')) c.label], ['Body work', 'Rooms']);

        await tapRowAction(tester, 'service-category', 'retire', massages.id);
        expect((await repo.categories('ws-1')).firstWhere((c) => c.id == massages.id).retired, isTrue);
        expect(await rowOffers(tester, 'service-category', 'restore', massages.id), isTrue);

        await tapRowAction(tester, 'service-category', 'restore', massages.id);
        expect((await repo.categories('ws-1')).firstWhere((c) => c.id == massages.id).retired, isFalse);
      });
    });
  }
}
