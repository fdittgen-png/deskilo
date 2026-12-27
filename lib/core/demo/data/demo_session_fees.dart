// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of freelance teachers in every Demo business, answered in memory: what the sessions given, the engagements
// and the suppliers of the open business say, and a bill that is one of its own purchases. Studio Brighton starts with a
// statement, and its classes are worth what the sales behind it say; every other business starts with none.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierStatus;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../demo_clock.dart' show demoDateOf;
import '../demo_space_ids.dart' show demoStudioSpaceId;
import '../routing/demo_routing_features.dart';
import '../seed/demo_course_features.dart';
import '../seed/demo_session_seed.dart';
import '../seed/demo_studio_fees.dart';
import '../seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import '../seed/purchasing/demo_purchasing_domain.dart';
import 'demo_money.dart';
import 'purchase_repository.dart';
import 'purchases/demo_purchase_rules.dart' show demoInState;
import 'supplier_repository.dart';

/// The bills of the fees, kept in the purchases of the Demo business: what the purchases page, what is owed and the
/// money reports read is what a statement is owed by.
class _DemoFeeBills implements FeeBills {
  const _DemoFeeBills(this.purchases, this.workspaceId);

  final FakePurchaseRepository purchases;
  final String workspaceId;

  PurchaseDetail? _bill(String id) {
    final i = purchases.doc(id);
    return i < 0 || purchases.held[i].summary.kind != PurchaseKind.bill ? null : purchases.held[i];
  }

  @override
  Future<SessionFeeBill?> bill(String purchaseId) async => switch (_bill(purchaseId)?.summary) {
    null => null,
    final s => SessionFeeBill(
      purchaseId: s.id,
      state: s.state.name,
      currency: s.currency,
      grossMinor: s.grossCents,
      reference: s.reference,
      date: s.dated,
    ),
  };

  @override
  Future<String?> supplierOf(String purchaseId) async => _bill(purchaseId)?.summary.supplierId;

  @override
  Future<bool> statesTax(String purchaseId) async => (_bill(purchaseId)?.summary.taxCents ?? 0) != 0;

  @override
  Future<String> make({
    required String supplierId,
    required int grossMinor,
    required String currency,
    required DateTime from,
  }) async {
    final request = 'fees-$supplierId-${from.year}-${from.month}-${purchases.held.length}';
    final id = await purchases.saveDraft(
      workspaceId,
      request,
      PurchaseBillDraft.withLines(
        supplierId: supplierId,
        originalDate: from,
        receivedOn: from,
        currency: currency,
        lines: [
          PurchaseLineDraft(
            grossCents: grossMinor,
            description: 'Fees of the month',
            recognitionKind: PurchasePurpose.operating.wire,
          ),
        ],
      ),
    );
    await purchases.submitBill(workspaceId, id, _bill(id)!.revision, '$request-submit');
    return id;
  }

  @override
  Future<({int creditedMinor, int paidMinor})?> settled(String purchaseId) async => purchases.settledOf(purchaseId);

  @override
  Future<void> requireGivingWay(String purchaseId, {required String invoiceId}) =>
      purchases.requireWithdrawal(workspaceId, purchaseId, invoiceId: invoiceId);

  @override
  Future<void> giveWay(String purchaseId, {required String invoiceId}) =>
      purchases.withdrawBill(workspaceId, purchaseId, invoiceId: invoiceId);

  @override
  Future<void> withdraw(String purchaseId) async {
    final i = purchases.doc(purchaseId);
    if (i >= 0) purchases.held[i] = demoInState(purchases.held[i], PurchaseState.cancelled);
  }
}

/// The rules and statements of each Demo business for as long as its money lives: a reset starts them again.
final _feesKept = Expando<SessionFeeStore>('demo fees');

/// What answers the fee of a class of the open Demo business, from the statements and the rules its fee pages show; null for
/// whoever may not read them now. Whether the fees are switched on is asked by the page.
({int minor, String currency})? Function(String classId)? demoClassFeesOf(Ref ref) =>
    switch (ref.read(sessionFeePortProvider)) {
      final InMemorySessionFees kept when kept.mayRead => kept.classFee,
      _ => null,
    };

/// Whether the supplier [id] of [kept] has a VAT number, checked or as somebody typed it.
bool _hasVatNumber(FakeSupplierRepository kept, String id) =>
    kept.suppliers.any((s) => s.id == id && (s.taxIdentifier.isNotEmpty || s.taxIdEntered.isNotEmpty));

/// The fees of the open Demo business whose money is [money].
Override demoSessionFeesOverride(DemoMoney Function(Ref ref) money) => sessionFeePortProvider.overrideWith((ref) {
  final owner = money(ref);
  final workspace = ref.watch(currentWorkspaceProvider).value;
  final workspaceId = workspace?.id ?? '';
  final me = ref.watch(myMemberProvider).value?.id;
  final held = ref.watch(myPermissionsProvider);
  final generates = ref.watch(feeMakesBillProvider(workspaceId)).value ?? true;
  final purchases = ref.watch(purchaseRepositoryProvider) as FakePurchaseRepository;
  final suppliers = ref.watch(supplierRepositoryProvider) as FakeSupplierRepository;
  final engagements = ref.watch(practitionerEngagementReaderProvider) as InMemoryPractitionerEngagements;
  final practitioners = demoSessionPractitioners[workspaceId] ?? const <SessionPractitioner>[];
  // the years behind the studio: null in every other business, which gave no session anybody is paid for
  final years = workspaceId == demoStudioSpaceId ? demoStudioHistoryOf(owner) : null;
  final books = FeeBooks(
    currency: workspace?.currencyCode ?? 'EUR',
    today: () => years?.today ?? demoDateOf(owner.clock()),
    sessions: () => years == null ? const [] : demoStudioGivenSessions(years),
    engagements: () => engagements.held(workspaceId),
    suppliers: () => [
      for (final s in suppliers.suppliers)
        FeeSupplier(id: s.id, name: s.name, active: s.status == SupplierStatus.active),
    ],
    practitionerNames: {for (final p in practitioners) p.id: p.displayName},
    serviceNames: {for (final s in owner.services) s.id: s.name},
    bills: _DemoFeeBills(purchases, workspaceId),
    generates: () => generates,
    hasVatNumber: (id) => _hasVatNumber(suppliers, id),
    approvesExpenses: () => held.contains(WorkspacePermission.approveExpenses),
    myPractitionerIds: () => {
      for (final p in practitioners)
        if (me != null && p.memberId == me) p.id,
    },
    worthOf: (id) =>
        years == null ? (minor: 0, missing: const [FeeWorthGap.unreadable]) : demoStudioSessionWorth(years, id),
  );
  return InMemorySessionFees(
    books,
    mayRead: held.contains(WorkspacePermission.managePurchases) && held.contains(WorkspacePermission.viewFinances),
    // nothing is kept for a business that is not known yet
    store: workspace == null ? null : _feesKept[owner] ??= years == null ? SessionFeeStore() : demoStudioFees(years),
  );
});
