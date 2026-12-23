// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is compared with the suppliers of a business while the app is being filmed is compared with the true ones, and
// what the pages say of them is invented: the check for a supplier already there, the records waiting for a decision,
// the bank details and the movements of the bank.
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/new_supplier.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/test_workspace_context.dart';

const _name = 'Papeterie Vraie';
const _taxId = 'FR40123456789';
const _iban = 'FR7630006000011234567890189';

/// The member the supplier is linked to: every invented name of the supplier is made from them.
const _member = 'm7';

/// The invented name of the supplier's own page.
final _invented = recordingName(_member, _name);

/// Suppliers that keep what a decision was taken on.
class _Suppliers extends FakeSupplierRepository {
  /// The record decided last and the supplier it went to.
  (String, String?)? decided;

  @override
  Future<String> resolveReview(String reviewId, String? supplierId) {
    decided = (reviewId, supplierId);
    return super.resolveReview(reviewId, supplierId);
  }
}

/// A business with one supplier, linked to a member; [id] is the supplier's.
Future<({_Suppliers suppliers, String id})> _business() async {
  final suppliers = _Suppliers();
  final id = await suppliers.save('ws-1', const SupplierDraft(name: _name, taxId: _taxId, countryCode: 'FR'));
  suppliers.partyMembers[id] = _member;
  return (suppliers: suppliers, id: id);
}

/// The movements of a statement: two of the supplier, by its name and by the account beside it, and one of somebody else.
class _Bank implements BankStatementRepository {
  _Bank(this.supplier);

  /// The supplier a contract expects a debit of.
  final String supplier;

  /// The movement [id] of the party [name] with the account [iban].
  StoredBankLine _line(String id, String name, String iban, [Map<String, Object?> more = const {}]) => StoredBankLine.fromJson({
    'id': id, 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21', 'amount_cents': -7900,
    'currency': 'EUR', 'status': 'open', 'counterparty_name': name, 'counterparty_iban': iban, ...more,
  })!;

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [
    _line('l1', 'PAPETERIE  VRAIE', _iban, {
      'bill_candidates': [
        {
          'id': 'b1', 'obligation_id': 'b1', 'revision': 1, 'supplier': _name, 'reference': 'R-1', 'due_on': '2026-10-25',
          'amount_cents': 7900, 'remaining_cents': 7900, 'iban_matches': true, //
        },
      ],
    }),
    _line('l2', 'P. VRAIE SARL', _iban),
    _line('l3', 'Hugo Perrault', ''),
  ];

  @override
  Future<PurchaseBankLines> fetchPurchaseLines(String workspaceId, String purchaseId) async => PurchaseBankLines(
    from: PurchaseBankLine(
      id: 'l1',
      statementId: 's1',
      bookingDate: DateTime.utc(2026, 10, 20),
      amountCents: -7900,
      currency: 'EUR',
      counterpartyName: _name,
      reference: 'VIR-55',
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// [child] in the app, with the suppliers of [suppliers], filmed or not.
Future<void> _pump(WidgetTester tester, _Suppliers suppliers, Widget child, {bool filming = true}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        testReadyWorkspaceContext(), // the form needs the tax settings of the business
        recordingSwitch(start: filming).override,
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageBilling}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Types [name] and the number the supplier already has into the form that is open, and saves.
Future<void> _saveSame(WidgetTester tester, {String name = 'Another name', String taxId = _taxId}) async {
  await tester.enterText(find.byKey(const ValueKey('supplier-name')), name);
  await tester.enterText(find.byKey(const ValueKey('supplier-tax-id')), taxId);
  await tester.pump();
  await tester.ensureVisible(find.byKey(const ValueKey('supplier-save')));
  await tester.tap(find.byKey(const ValueKey('supplier-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new supplier with the number of one already there is told, under the invented name', (tester) async {
    final b = await _business();
    final made = <String>[];
    await _pump(
      tester,
      b.suppliers,
      WithNewSupplier(
        workspaceId: 'ws-1',
        onMade: made.add,
        builder: (add) => TextButton(onPressed: add, child: const Text('add')),
      ),
    );
    await tester.tap(find.text('add'));
    await tester.pump(const Duration(milliseconds: 300)); // the suppliers are read before the form opens
    await tester.pumpAndSettle();
    await _saveSame(tester);
    final problem = find.byKey(const ValueKey('supplier-save-problem'));
    expect(find.descendant(of: problem, matching: find.textContaining(_invented)), findsOneWidget);
    expect(find.textContaining('Vraie'), findsNothing);
    expect(b.suppliers.suppliers, hasLength(1), reason: 'nothing was saved twice');
    await tester.tap(find.descendant(of: problem, matching: find.byType(TextButton)));
    await tester.pumpAndSettle();
    expect(made, [b.id]);
  });

  testWidgets('the list of suppliers says the same, for a number and for a name', (tester) async {
    final b = await _business();
    await _pump(tester, b.suppliers, const SuppliersView(workspaceId: 'ws-1'));
    await tester.tap(find.byKey(const ValueKey('supplier-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('supplier-name')), _name);
    await tester.pumpAndSettle();
    final similar = find.byKey(const ValueKey('supplier-similar-name'));
    expect(find.descendant(of: similar, matching: find.textContaining(_invented)), findsOneWidget);
    expect(find.descendant(of: similar, matching: find.textContaining('Vraie')), findsNothing);
    await _saveSame(tester);
    expect(
      find.descendant(of: find.byKey(const ValueKey('supplier-save-problem')), matching: find.textContaining(_invented)),
      findsOneWidget,
    );
  });

  testWidgets('a record waiting for its supplier is shown invented and decided as it is', (tester) async {
    final b = await _business();
    b.suppliers.reviews.add(
      SupplierReview(
        id: 'r1',
        reason: SupplierReviewReason.unverifiedIdentifier,
        sourceName: 'Vraie et Fils',
        sourceIdentifier: 'FR99888777666',
        candidateIds: [b.id],
      ),
    );
    await _pump(tester, b.suppliers, const SuppliersView(workspaceId: 'ws-1'));
    final tile = find.byKey(const ValueKey('supplier-review-r1'));
    expect(find.descendant(of: tile, matching: find.textContaining(recordingName('r1', 'x'))), findsOneWidget);
    for (final real in ['Vraie', '99888777666']) {
      expect(find.textContaining(real), findsNothing);
    }
    final link = find.byKey(ValueKey('supplier-review-link-${b.id}'));
    expect(find.descendant(of: link, matching: find.textContaining(_invented)), findsOneWidget);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(b.suppliers.decided, ('r1', b.id));
  });

  for (final filming in [true, false]) {
    test('the bank details and the movements of a supplier have the name of its page, filming: $filming', () async {
      final b = await _business();
      b.suppliers.bank[b.id] = [
        const SupplierBankRevision(
          revision: 2,
          accountHolder: _name,
          iban: _iban,
          bic: 'AGRIFRPP',
          validation: BankValidation.valid,
          detail: 'Vraie, checked',
          changedAt: '2026-10-01',
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          ...standardTestOverrides(),
          recordingSwitch(start: filming).override,
          currentWorkspaceProvider.overrideWith((ref) async => (await FakeWorkspaceRepository.withWorkspace().fetchMyWorkspaces()).single),
          supplierRepositoryProvider.overrideWithValue(b.suppliers),
          bankStatementRepositoryProvider.overrideWithValue(_Bank(b.id)),
          invoicesProvider.overrideWith((ref) async => const []),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
        ],
      );
      addTearDown(container.dispose);
      final history = supplierBankHistoryProvider((workspaceId: 'ws-1', supplierId: b.id));
      container.listen(history, (_, _) {});
      final details = (await container.read(history.future)).single;
      final name = filming ? _invented : _name;
      expect((details.revision, details.validation, details.accountHolder), (2, BankValidation.valid, name));
      expect(details.iban, filming ? recordingAccount(_member, _iban) : _iban);
      expect('${details.bic} ${details.detail}', filming ? isNot(contains('Vraie')) : contains('Vraie'));

      await container.read(currentWorkspaceProvider.future); // the business is open before its statement is
      final list = bankWorkListProvider('s1');
      container.listen(list, (_, _) {});
      final lines = [for (final i in (await container.read(list.future)).items) i.line];
      expect(lines[0].counterpartyName, filming ? _invented : 'PAPETERIE  VRAIE');
      expect(lines[0].billCandidates.single.supplier, name);
      expect(lines[1].counterpartyName, filming ? _invented : 'P. VRAIE SARL', reason: 'the account of the supplier');
      expect(lines[2].counterpartyName, filming ? isNot(anyOf(_invented, 'Hugo Perrault')) : 'Hugo Perrault');
      final paid = await container.read(purchaseBankLinesProvider((workspaceId: 'ws-1', purchaseId: 'p1')).future);
      expect(paid.from!.counterpartyName, name);
    });
  }
}
