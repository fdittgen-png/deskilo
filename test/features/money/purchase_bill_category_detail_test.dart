// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill's expense category after its capture: the purchase detail names it, the purchase list (the sheet and the
// table) is narrowed to one category, and a draft bill's category is changed from its detail through the category
// command alone, never a save of the whole draft (which would reset what the detail does not read back). The Demo
// repository refuses and replays that command as the server does. All of it only while the business keeps its expense
// categories.
import 'package:deskilo/core/codes/dk_code.dart';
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
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';

final _en = AppLocalizationsEn();
const _ws = 'ws';

/// The drafts and the category changes the screens sent, as the server would read them.
class _Recording extends FakePurchaseRepository {
  final sent = <Map<String, Object?>>[];
  final categorySets = <({String requestId, String purchaseId, String? categoryId, int revision})>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft.toPayload());
    return super.saveDraft(workspaceId, requestId, draft);
  }

  @override
  Future<PurchaseCategorySet> setBillCategory(String workspaceId, String requestId, PurchaseBillCategoryChange change) {
    categorySets.add((
      requestId: requestId,
      purchaseId: change.purchaseId,
      categoryId: change.categoryId,
      revision: change.expectedRevision,
    ));
    return super.setBillCategory(workspaceId, requestId, change);
  }
}

/// Three bills: two under supplies, one under equipment. The first is a draft with a stated tax, a place and a due
/// day; the others are approved.
Future<_Recording> _bills() async {
  final repo = _Recording();
  await repo.saveDraft(
    _ws,
    'r-1',
    oneLineBill(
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
      oneLineBill(grossCents: 5000, reference: ref, supplierId: 's-1', categoryId: '$_ws-cat-$cat'),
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

  testWidgets("a draft's category is changed from its detail by the category command alone", (tester) async {
    final repo = await _bills();
    final before = repo.held.firstWhere((d) => d.summary.reference == 'PAPER-1');
    await _sheet(tester, repo);
    await _open(tester, 'PAPER-1');
    await _choose(tester, 'purchase-category-change', _en.expenseCategoryEquipment);

    final change = repo.categorySets.single;
    expect(
      (change.purchaseId, change.categoryId, change.revision),
      (before.summary.id, '$_ws-cat-equipment', before.revision),
      reason: 'the bill, the category chosen and the revision the detail read',
    );
    expect(repo.sent, isEmpty, reason: 'the draft is not saved again whole');
    final saved = repo.held.firstWhere((d) => d.summary.reference == 'PAPER-1');
    expect(saved.summary.categoryId, '$_ws-cat-equipment');
    expect(saved.revision, before.revision + 1);
    expect(
      (saved.dueOn, saved.lines.single.grossCents, saved.lines.single.taxCents, saved.lines.single.resourceId),
      (before.dueOn, 1200, 200, 'office-2'),
      reason: 'everything but the category is kept',
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('purchase-category-change')),
        matching: find.text(_en.expenseCategoryEquipment),
      ),
      findsOneWidget,
      reason: 'the detail reads the draft again',
    );
  });

  test('the Demo refuses and replays a category change as the server does', () async {
    final repo = await _bills();
    final draft = repo.held.firstWhere((d) => d.summary.reference == 'PAPER-1');
    final approved = repo.held.firstWhere((d) => d.summary.reference == 'DESK-3');
    final change = PurchaseBillCategoryChange(detail: draft, categoryId: '$_ws-cat-equipment');

    final first = await repo.setBillCategory(_ws, 'c-1', change);
    expect(first, (revision: draft.revision + 1, categoryId: '$_ws-cat-equipment'));
    expect(await repo.setBillCategory(_ws, 'c-1', change), first, reason: 'the same request id answers the same');

    Future<String?> refusal(String requestId, PurchaseBillCategoryChange c) async {
      try {
        await repo.setBillCategory(_ws, requestId, c);
        return null;
      } on PostgrestException catch (e) {
        return e.code;
      }
    }

    expect(await refusal('c-2', change), DkCode.dk409, reason: 'read before the first change: a stale revision');
    expect(
      await refusal('c-3', PurchaseBillCategoryChange(detail: approved, categoryId: '$_ws-cat-coffee')),
      DkCode.dkd01,
      reason: 'an approved bill keeps its category',
    );
    expect(repo.held.firstWhere((d) => d.summary.reference == 'DESK-3').summary.categoryId, '$_ws-cat-equipment');

    final cleared = await repo.setBillCategory(
      _ws,
      'c-clear',
      PurchaseBillCategoryChange(detail: repo.held.firstWhere((d) => d.summary.id == draft.summary.id), categoryId: null),
    );
    expect(cleared.categoryId, isNull, reason: 'none files the draft under none');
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
