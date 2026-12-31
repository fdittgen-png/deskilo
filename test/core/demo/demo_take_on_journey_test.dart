// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A visitor of the Demo brings a file: what it adds is in the lists, on the shelf and behind its page, and what is
// refused can be corrected and brought again. The examples hold in every language the app is written in.
import 'dart:typed_data';

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/take_on/application/take_on_choice.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_workbook.dart';
import 'package:deskilo/features/take_on/presentation/take_on_texts.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart' show BackButton, Locale, Size, ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// Hands [lines] of [kind] over to [workspaceId] in [container], checks and adds them, and answers the lines.
Future<List<TakeOnRow>> _bring(
  ProviderContainer container,
  String workspaceId,
  TakeOnKind kind,
  List<Map<String, String>> lines, {
  String mark = 'a',
}) async {
  final files = container.read(takeOnRepositoryProvider);
  final file = TakeOnFile(
    kind: kind,
    name: 'example.xlsx',
    sha256: '$mark-${kind.wire}',
    lines: [for (final (i, values) in lines.indexed) TakeOnLine(i + 4, values)],
  );
  final id = (await files.stage(workspaceId, file, requestId: '$mark-${kind.wire}')).batchId;
  await files.check(workspaceId, id);
  await files.apply(workspaceId, id);
  return files.allLines(workspaceId, id);
}

void main() {
  final en = englishL10n;

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('${size.width.toInt()}: the owner of the practice goes from the setup guide to the files and back', (
      tester,
    ) async {
      final (_, _, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: size);
      router.go(Routes.setup);
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('setup-guide-from-file'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), Routes.takeOn);
      expect(find.byKey(const ValueKey('take-on-example-customers')), findsOneWidget);
      await tester.tap(find.byType(BackButton).hitTestable());
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), Routes.setup);
      expect(row, findsOneWidget);
    });
  }

  testWidgets('the owner of the practice takes the example of customers, corrects the refused line and brings it', (
    tester,
  ) async {
    final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: const Size(1440, 900));
    Finder key(String name) => find.byKey(ValueKey(name));
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.pumpAndSettle();
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Future<List<String>> customers() async => [
      for (final c in await container.read(billingCustomersProvider(demoPracticeSpaceId).future)) c.displayName,
    ];
    final before = await customers();
    router.go(Routes.takeOn);
    await tester.pumpAndSettle();
    await tap(key('take-on-example-customers'));
    await tap(key('take-on-check'));

    // the page of the file: nine lines, one without a name, one there twice, and one with the name of a member
    expect(find.text(en.takeOnReasonMissing(en.exportColumnNameCompany)), findsOneWidget);
    expect(find.text(en.takeOnReasonRepeated(en.takeOnColumnKey, '5')), findsOneWidget);
    await tap(key('take-on-lines-remarked'));
    // the practice has no customers yet; of its member only the name agrees, which is said without a question
    expect(find.text(en.alreadyHereProbably), findsNothing);
    expect(find.textContaining('Ada Lindqvist is here already: member'), findsOneWidget);
    expect(await customers(), before, reason: 'a check writes nothing');
    await tap(key('take-on-add'));
    expect((await customers()).toSet().difference(before.toSet()), {
      'Ashdown Joinery', 'Harbour Lane Bakery', 'Marlene VOSS', 'Quillfeather Books', 'Tobias RENNER', //
      'Pebble & Pine Studio',
      // a line that is marked is added like every other; its whole name stands in one column, so all of it is the family name
      'ADA LINDQVIST',
    });

    // the page behind a line
    await tap(key('take-on-lines-accepted'));
    await tap(key('take-on-open-4'));
    expect(find.text('Ashdown Joinery'), findsWidgets);
    expect(router.state.uri.path, startsWith(Routes.moneyCustomers));

    // the refused lines are kept as a file, the name is put in, and that file is brought
    final repository = container.read(takeOnRepositoryProvider);
    final brought = (await repository.batches(demoPracticeSpaceId)).first;
    final refused = await repository.allLines(demoPracticeSpaceId, brought.id, filter: TakeOnFilter.refused);
    expect([for (final row in refused) row.key], ['1004', '1002']);
    final corrected = [
      for (final row in refused)
        TakeOnRow(
          line: row.line,
          key: row.key,
          refusal: row.refusal,
          values: {...?row.values, if (row.key == '1004') 'company': 'Millstone Pottery'},
        ),
    ];
    final words = await takeOnWords(en, locale: 'en', units: const []);
    final bytes = takeOnRefusedFile(
      TakeOnKind.customers,
      corrected,
      takeOnFileWords(en, TakeOnKind.customers, words),
      reasonOf: (refusal) => takeOnReasonText(en, refusal),
    );
    final choice = await container
        .read(takeOnChooserProvider)
        .read(XFile.fromData(Uint8List.fromList(bytes), path: 'refused.xlsx'), TakeOnKind.customers, words);
    final id = await container
        .read(takeOnHandOverProvider)
        .handOver(demoPracticeSpaceId, (choice as TakeOnChoiceRead).file);
    // the task reads the list of files again, which this test goes past
    container.invalidate(takeOnBatchesProvider(demoPracticeSpaceId));
    router.go(Routes.takeOnFile(id));
    await tester.pumpAndSettle();
    await tap(key('take-on-add'));
    final after = await customers();
    expect(after, contains('Millstone Pottery'));
    expect(after.length, before.length + 8);
    expect(after.where((name) => name == 'Harbour Lane Bakery'), hasLength(1));
  });

  group('in the reference business', () {
    const ws = demoFirstSpaceId;
    late ProviderContainer container;

    Future<List<Map<String, String>>> example(TakeOnKind kind) =>
        container.read(takeOnExampleProvider)!(ws, kind, 'en');

    setUp(() async {
      container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()))
        ..listen(currentWorkspaceProvider, (_, _) {})
        ..listen(myPermissionsProvider, (_, _) {});
      addTearDown(container.dispose);
      await container.read(currentWorkspaceProvider.future);
      await pumpEventQueue();
    });

    test('suppliers are in their list, and the one without a name is not', () async {
      final rows = await _bring(container, ws, TakeOnKind.suppliers, await example(TakeOnKind.suppliers));
      expect(rows.where(TakeOnFilter.accepted.holds), hasLength(4));
      final refused = rows.singleWhere(TakeOnFilter.refused.holds).refusal!;
      expect(takeOnReasonText(en, refused), en.takeOnReasonMissing(en.exportColumnNameName));
      final suppliers = {for (final s in await container.read(suppliersProvider(ws).future)) s.id: s.name};
      expect(suppliers[rows.first.recordId], 'Willowbrook Paper');
    });

    test('a supplier number and a VAT number another supplier has are refused, and a like name is remarked', () async {
      final taken = (await container.read(suppliersProvider(ws).future)).first;
      final rows = await _bring(container, ws, TakeOnKind.suppliers, [
        {'key': '1', 'name': 'Oakhurst', 'number': taken.number},
        {'key': '2', 'name': 'Elmhurst', 'number': 'E-7', 'vat_id': 'DE129273398'},
        {'key': '3', 'name': 'Ashhurst', 'number': 'E-7'},
        {'key': '4', 'name': 'Birchhurst', 'vat_id': 'de 129 273 398'},
        {'key': '5', 'name': taken.name},
      ]);
      String? said(int i) => rows[i].refusal == null ? null : takeOnReasonText(en, rows[i].refusal!);
      expect(said(0), en.takeOnReasonTaken(en.suppliersFieldNumber));
      expect(said(1), isNull);
      // these two were free when they were checked: the line before took what they bring
      expect(said(2), en.takeOnReasonTaken(en.suppliersFieldNumber));
      expect(said(3), en.takeOnReasonTaken(en.exportColumnNameVatId));
      expect(rows[4].remarks.single.id, taken.id);
    });

    test('the example of customers has a customer, a member and new people, marked as the forms mark them', () async {
      final rows = await _bring(container, ws, TakeOnKind.customers, await example(TakeOnKind.customers));
      final marked = {
        for (final row in rows)
          if (row.remarks.isNotEmpty) row.key: row.remarks.first,
      };
      expect({for (final hit in marked.values) hit.kind}, {PersonHitKind.customer, PersonHitKind.member});
      expect(marked, hasLength(2));
      for (final MapEntry(:key, value: hit) in marked.entries) {
        expect(hit.name, isNotEmpty);
        expect(rows.where((row) => row.key == key).single.verdict, TakeOnVerdict.accepted, reason: 'a remark refuses nothing');
      }
      expect(rows.where((row) => row.remarks.isEmpty && row.verdict == TakeOnVerdict.accepted), isNotEmpty);
    });

    test('items are in their list, and their stock is worth what the file said', () async {
      final items = await _bring(container, ws, TakeOnKind.items, await example(TakeOnKind.items));
      expect(items.where(TakeOnFilter.accepted.holds), hasLength(4));
      expect(
        takeOnReasonText(en, items.singleWhere(TakeOnFilter.refused.holds).refusal!),
        en.takeOnReasonPlaceUnknown(en.stockRegistryHomePlace),
      );
      final names = {for (final i in await container.read(stockItemsProvider(ws).future)) i.id: i.name};
      expect(names[items.first.recordId], 'Folding chair');
      final listed = (await container.read(stockRegistryProvider).page(ws)).rows;
      final chair = listed.singleWhere((row) => row.itemId == items.first.recordId);
      expect((chair.priceCents, chair.barcode), (4500, 'CHAIR-01'), reason: 'the list shows what the file said');

      final before = (await container.read(stockTraceReaderProvider).valuation(ws)).knownTotalMinor;
      final shelves = await _bring(container, ws, TakeOnKind.stock, await example(TakeOnKind.stock));
      expect(shelves.where(TakeOnFilter.accepted.holds), hasLength(4));
      expect(
        takeOnReasonText(en, shelves.singleWhere(TakeOnFilter.refused.holds).refusal!),
        en.takeOnReasonItemUnknown,
      );
      final value = await container.read(stockTraceReaderProvider).valuation(ws);
      // 14 at 22.00, 6 at 19.50, 20 at 3.20 and 8 at 9.00
      expect(value.knownTotalMinor - before, 30800 + 11700 + 6400 + 7200);
      expect(value.lines.map((l) => l.itemId), contains(items.first.recordId));

      final again = await _bring(container, ws, TakeOnKind.stock, [
        {'item': 'CHAIR-01', 'place': 'MAIN', 'quantity': '1'},
      ], mark: 'b');
      expect(takeOnReasonText(en, again.single.refusal!), en.takeOnReasonOpeningExists);
    });

    test('the example of the shelves can be taken before that of the items', () async {
      final rows = await _bring(container, ws, TakeOnKind.stock, await example(TakeOnKind.stock));
      expect(rows.where(TakeOnFilter.accepted.holds), hasLength(4));
      expect(rows.singleWhere(TakeOnFilter.refused.holds).refusal!.reason, 'unknown');
    });

    test('what a store refuses at the last moment is a refused line with a sentence', () async {
      final rows = await _bring(container, ws, TakeOnKind.stock, [
        {'item': 'MUG-001', 'place': 'BRANCH', 'quantity': 'many'},
        {'item': 'MUG-001', 'place': 'SHELF-A', 'quantity': '2', 'unit_cost': 'dear'},
      ]);
      expect(
        [for (final row in rows) takeOnReasonText(en, row.refusal!)],
        [
          en.takeOnReasonNotANumber(en.standaloneInvoiceLineQuantity),
          en.takeOnReasonNotANumber(en.takeOnColumnUnitCost),
        ],
      );
    });
  });

  test('one file of the practice stands there, and its accepted lines are suppliers it has', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(container.dispose);
    final files = container.read(takeOnRepositoryProvider);
    expect(files, isA<InMemoryTakeOnRepository>());
    final batch = (await files.batches(demoPracticeSpaceId)).single;
    expect((batch.state, batch.counts.accepted, batch.counts.refused), (TakeOnState.applied, 3, 1));
  });

  test('every language has examples with their refusals', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(Locale(locale.languageCode));
      List<List<String>> table(String text) => [for (final line in text.split('\n')) line.split(';')];
      final customers = table(l10n.demoTakeOnCustomers);
      expect([for (final row in customers) row.length], List.filled(8, 8), reason: '$locale');
      expect(customers.where((row) => row.sublist(1, 4).every((cell) => cell.isEmpty)), hasLength(1));
      expect({for (final row in customers) row.first}, hasLength(7));
      final suppliers = table(l10n.demoTakeOnSuppliers);
      expect([for (final row in suppliers) row.length], List.filled(5, 7), reason: '$locale');
      expect(suppliers.where((row) => row[1].isEmpty), hasLength(1));
      final items = table(l10n.demoTakeOnItems);
      expect([for (final row in items) row.length], List.filled(5, 5), reason: '$locale');
      expect(items.where((row) => row.last != 'MAIN'), hasLength(1));
    }
  });
}
