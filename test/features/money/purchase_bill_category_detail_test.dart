// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill's expense category after its capture: the purchase detail names it, the purchase list (the sheet and the
// table) is narrowed to one category, and a draft bill's category is changed from its detail through the bill's own
// save, which sends the draft again whole. All of it only while the business keeps its expense categories.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final _en = AppLocalizationsEn();
const _ws = 'ws';

/// The drafts the screens sent, as the server would read them.
class _Recording extends FakePurchaseRepository {
  final sent = <Map<String, Object?>>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft.toPayload());
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

/// Three bills: two under supplies, one under equipment. The first is a draft with a stated tax, a place and a due
/// day; the others are approved.
Future<_Recording> _bills() async {
  final repo = _Recording();
  await repo.saveDraft(
    _ws,
    'r-1',
    PurchaseBillDraft(
      grossCents: 1200,
      taxCents: 200,
      reference: 'PAPER-1',
      description: 'Printer paper',
      supplierId: 's-1',
      categoryId: '$_ws-cat-supplies',
      dueOn: DateTime(2027, 1, 15),
      place: const PurchasePlace(kind: 'office', id: 'office-2', name: 'Office 2'),
    ),
  );
  for (final (id, ref, cat) in [('r-2', 'PENS-2', 'supplies'), ('r-3', 'DESK-3', 'equipment')]) {
    final saved = await repo.saveDraft(
      _ws,
      id,
      PurchaseBillDraft(grossCents: 5000, reference: ref, supplierId: 's-1', categoryId: '$_ws-cat-$cat'),
    );
    final i = repo.held.indexWhere((d) => d.summary.id == saved);
    final d = repo.held[i];
    repo.held[i] = _approved(d);
  }
  repo.sent.clear();
  return repo;
}

/// [d] approved, as the decision leaves it.
PurchaseDetail _approved(PurchaseDetail d) => PurchaseDetail(
  summary: PurchaseSummary(
    id: d.summary.id,
    kind: d.summary.kind,
    state: PurchaseState.approved,
    category: d.summary.category,
    reference: d.summary.reference,
    currency: d.summary.currency,
    grossCents: d.summary.grossCents,
    supplierId: d.summary.supplierId,
    categoryId: d.summary.categoryId,
  ),
  revision: d.revision,
  lines: d.lines,
  sources: d.sources,
);

List<Override> _overrides(_Recording repo, {required bool categoriesOn}) => [
  purchaseRepositoryProvider.overrideWithValue(repo),
  expenseCategoryRepositoryProvider.overrideWith((ref) => InMemoryExpenseCategories()),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.purchases,
    if (categoriesOn) WorkspaceFeature.expenseCategories,
  }),
];

Future<void> _sheet(WidgetTester tester, _Recording repo, {bool canCapture = true, bool categoriesOn = true}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(repo, categoriesOn: categoriesOn),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: PurchasesView(workspaceId: _ws, canCapture: canCapture)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String field, String option) async {
  await tester.ensureVisible(find.byKey(ValueKey(field)));
  await tester.tap(find.byKey(ValueKey(field)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String reference) async {
  await tester.tap(find.textContaining(reference));
  await tester.pumpAndSettle();
}

Finder _row(String reference) => find.textContaining(reference);

void main() {
  testWidgets('the detail of a bill names its category', (tester) async {
    await _sheet(tester, await _bills());
    await _open(tester, 'DESK-3');
    expect(
      find.byKey(const ValueKey('purchase-category-shown')),
      findsOneWidget,
      reason: 'an approved bill shows its category; it no longer changes',
    );
    expect(find.text(_en.labelWithValue(_en.moneyExpenseCategoryLabel, _en.expenseCategoryEquipment)), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-category-change')), findsNothing);
  });

  testWidgets('the list is narrowed to one category, and back to all', (tester) async {
    await _sheet(tester, await _bills());
    expect(_row('PAPER-1'), findsOneWidget);
    expect(_row('DESK-3'), findsOneWidget);

    await _choose(tester, 'purchase-category-filter', _en.expenseCategoryEquipment);
    expect(_row('DESK-3'), findsOneWidget);
    expect(_row('PAPER-1'), findsNothing);
    expect(_row('PENS-2'), findsNothing);

    await _choose(tester, 'purchase-category-filter', _en.expenseCategoryCoffee);
    expect(find.text(_en.purchaseCategoryNone), findsOneWidget);

    await _choose(tester, 'purchase-category-filter', _en.purchaseCategoryAll);
    expect(_row('PAPER-1'), findsOneWidget);
    expect(_row('PENS-2'), findsOneWidget);
    expect(_row('DESK-3'), findsOneWidget);
  });

  testWidgets("a draft's category is changed from its detail; the draft is sent again whole", (tester) async {
    final repo = await _bills();
    await _sheet(tester, repo);
    await _open(tester, 'PAPER-1');
    await _choose(tester, 'purchase-category-change', _en.expenseCategoryEquipment);

    final sent = repo.sent.single;
    expect(sent['category_id'], '$_ws-cat-equipment');
    expect(sent['purchase_id'], isNotNull);
    expect((sent['supplier_id'], sent['original_reference'], sent['due_on']), ('s-1', 'PAPER-1', '2027-01-15'));
    final line = (sent['lines']! as List).single as Map<String, Object?>;
    expect(
      (line['gross_cents'], line['tax_cents'], line['description'], line['resource_kind'], line['resource_id']),
      (1200, 200, 'Printer paper', 'office', 'office-2'),
    );
    final saved = repo.held.firstWhere((d) => d.summary.reference == 'PAPER-1');
    expect(saved.summary.categoryId, '$_ws-cat-equipment');
    expect(saved.revision, 2);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('purchase-category-change')),
        matching: find.text(_en.expenseCategoryEquipment),
      ),
      findsOneWidget,
      reason: 'the detail reads the draft again',
    );
  });

  testWidgets('who may not capture bills reads the draft\'s category without changing it', (tester) async {
    await _sheet(tester, await _bills(), canCapture: false);
    await _open(tester, 'PAPER-1');
    expect(find.text(_en.labelWithValue(_en.moneyExpenseCategoryLabel, _en.expenseCategorySupplies)), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-category-change')), findsNothing);
  });

  testWidgets('with the expense categories off: no filter, no category in the detail', (tester) async {
    await _sheet(tester, await _bills(), categoriesOn: false);
    expect(find.byKey(const ValueKey('purchase-category-filter')), findsNothing);
    await _open(tester, 'PAPER-1');
    expect(find.byKey(const ValueKey('purchase-category-shown')), findsNothing);
    expect(find.byKey(const ValueKey('purchase-category-change')), findsNothing);
  });

  testWidgets('the purchases table is narrowed to one category', (tester) async {
    final repo = await _bills();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: PurchasesDesk(workspaceId: _ws, held: {}, doors: [])),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._overrides(repo, categoriesOn: true),
          payablesProvider.overrideWith((ref, ws) async => const []),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_row('PAPER-1'), findsOneWidget);

    await _choose(tester, 'purchase-category-filter', _en.expenseCategoryEquipment);
    expect(_row('DESK-3'), findsOneWidget);
    expect(_row('PAPER-1'), findsNothing);
    expect(_row('PENS-2'), findsNothing);
  });

  test('only a draft bill changes its category; the filter keeps all without a category', () {
    PurchaseDetail doc(PurchaseKind kind, PurchaseState state) => PurchaseDetail(
      summary: PurchaseSummary(id: 'p', kind: kind, state: state, category: '', reference: '', currency: ''),
      revision: 1,
      lines: const [],
      sources: const [],
    );
    expect(mayChangeBillCategory(doc(PurchaseKind.bill, PurchaseState.draft)), isTrue);
    expect(mayChangeBillCategory(doc(PurchaseKind.bill, PurchaseState.pending)), isFalse);
    expect(mayChangeBillCategory(doc(PurchaseKind.memberReceipt, PurchaseState.draft)), isFalse);
    const a = PurchaseSummary(
      id: 'a', kind: PurchaseKind.bill, state: PurchaseState.draft, category: '', reference: '', currency: '',
      categoryId: 'c-1',
    );
    const b = PurchaseSummary(
      id: 'b', kind: PurchaseKind.bill, state: PurchaseState.draft, category: '', reference: '', currency: '',
    );
    expect(purchasesInCategory([a, b], null), [a, b]);
    expect(purchasesInCategory([a, b], 'c-1'), [a]);
  });
}
