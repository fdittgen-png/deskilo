// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the fees of freelance teachers are set, stated and read, and what is read again after one changed. The Demo overrides
// the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/settings/setting_defaults.g.dart';
import '../../money/domain/purchase.dart' show PurchaseKind, PurchaseState, PurchaseSummary;
import '../../money/providers/purchase_providers.dart' show payablesProvider, purchasesProvider, toPayProvider;
import '../../money/providers/supplier_providers.dart' show shownWithSuppliers;
import '../../workspace/domain/workspace_feature.dart' show WorkspaceFeature;
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../../workspace/providers/settings_providers.dart' show settingsSetProvider;
import '../../workspace/providers/workspace_providers.dart' 
    show currentWorkspaceProvider, enabledFeaturesSyncProvider, myPermissionsProvider;
import '../application/session_fee_commands.dart';
import '../data/supabase_session_fees.dart';
import '../domain/session_fee_on_confirm.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import '../domain/studio_pages.dart' show feePageFeatures, mayManageFees, mayTeach;
import 'recorded_session_fees.dart';
import 'recorded_session_providers.dart' show shownWithPractitioners;

export '../data/in_memory_fee_books.dart' show FeeBills, FeeBooks, GivenSession, GivenSessionState, InMemoryFeeBills;
export '../data/in_memory_fee_lines.dart' show SessionFeeStore;
export '../data/in_memory_session_fees.dart' show InMemorySessionFees;
export '../domain/session_fee_on_confirm.dart';
export '../domain/session_fee_port.dart';
export '../domain/session_fee_rules.dart';
export '../domain/session_fee_statements.dart';
export '../domain/session_fee_worth.dart' show FeeWorth, FeeWorthGap;

/// Where fees are set, stated and read.
final sessionFeePortProvider = Provider<SessionFeePort>(
  (ref) => SupabaseSessionFees(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands about fees: one per port, so a lost answer is recovered with the same request id.
final sessionFeeCommandsProvider = Provider<SessionFeeCommands>(
  (ref) => SessionFeeCommands(ref.watch(sessionFeePortProvider)),
);

/// Whether fees are shown to the signed-in person at the desk: the features are on and the rights are theirs.
final feesShownProvider = Provider.autoDispose<bool>((ref) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  return feePageFeatures.every(on.contains) && mayManageFees(ref.watch(myPermissionsProvider));
});

/// What one teacher earns under each engagement.
final sessionFeeRulesProvider = FutureProvider.autoDispose
    .family<List<SessionFeeRule>, ({String workspaceId, String practitionerId})>(
      (ref, key) => ref.watch(sessionFeePortProvider).rules(key.workspaceId, practitionerId: key.practitionerId),
      name: 'sessionFeeRulesProvider',
    );

/// The [read] of the statements as a page of [workspaceId] shows it: while the app is being filmed the suppliers and the
/// teachers have the invented names of their own pages.
Future<FeeStatementsRead> _shownFees(Ref ref, String workspaceId, Future<FeeStatementsRead> read) => shownWithPractitioners(
  ref,
  workspaceId,
  shownWithSuppliers(ref, workspaceId, read, recordingFeeSuppliers),
  recordingFeeTeachers,
);

/// The statements of the month that starts on `month`, and the suppliers one can be made for.
final sessionFeeMonthProvider = FutureProvider.autoDispose
    .family<FeeStatementsRead, ({String workspaceId, DateTime month})>(
      (ref, key) => _shownFees(
        ref,
        key.workspaceId,
        ref.watch(sessionFeePortProvider).statements(key.workspaceId, day: key.month),
      ),
      name: 'sessionFeeMonthProvider',
    );

/// Every statement of one supplier, the latest month first.
final supplierFeesProvider = FutureProvider.autoDispose
    .family<FeeStatementsRead, ({String workspaceId, String supplierId})>(
      (ref, key) => _shownFees(
        ref,
        key.workspaceId,
        ref.watch(sessionFeePortProvider).statements(key.workspaceId, supplierId: key.supplierId),
      ),
      name: 'supplierFeesProvider',
    );

/// The bills of one supplier that belong to no fee statement and may still be owed, the latest first: those dated from
/// `from` on, the first day of the month the fees are of, since an invoice for them does not come before it.
final unlinkedFeeBillsProvider = FutureProvider.autoDispose
    .family<List<PurchaseSummary>, ({String workspaceId, String supplierId, DateTime from})>((ref, key) async {
      final fees = ref.watch(supplierFeesProvider((workspaceId: key.workspaceId, supplierId: key.supplierId)).future);
      final bills = await ref.watch(purchasesProvider(key.workspaceId).future);
      final linked = {
        for (final s in (await fees).statements) ...[?s.document?.purchaseId, ?s.invoice?.purchaseId],
      };
      return [
        for (final b in bills)
          if (b.kind == PurchaseKind.bill &&
              b.supplierId == key.supplierId &&
              const {PurchaseState.draft, PurchaseState.pending, PurchaseState.approved}.contains(b.state) &&
              !linked.contains(b.id) &&
              !(b.dated?.isBefore(key.from) ?? false))
            b,
      ];
    }, name: 'unlinkedFeeBillsProvider');

/// The setting of the business [workspaceId]: whether a confirmed statement makes a bill, or the supplier's invoice is awaited.
/// A statement says itself what holds for its supplier ([SessionFeeStatement.makesBill]).
final feeMakesBillProvider = FutureProvider.autoDispose.family<bool, String>((ref, workspaceId) async {
  final rules = await ref.watch(settingsSetProvider(workspaceId).future);
  return (rules.effective['sessions.fee_on_confirm'] ?? SettingDefaults.sessionsFeeOnConfirm) == 'generate';
}, name: 'feeMakesBillProvider');

/// What confirming a statement of one supplier does, for the sheet that changes it.
final feeOnConfirmProvider = FutureProvider.autoDispose
    .family<FeeOnConfirmChoice, ({String workspaceId, String supplierId})>((ref, key) async {
      final usual = ref.watch(feeMakesBillProvider(key.workspaceId).future);
      final terms = ref.watch(sessionFeePortProvider).supplierTerms(key.workspaceId, key.supplierId)..ignore();
      final makesBill = await usual;
      return FeeOnConfirmChoice(
        terms: await terms,
        usual: makesBill ? FeeOnConfirm.writeBill : FeeOnConfirm.awaitInvoice,
      );
    }, name: 'feeOnConfirmProvider');

/// The confirmed statements the signed-in teacher has lines on.
final myFeeStatementsProvider = FutureProvider.autoDispose.family<List<MyFeeStatement>, String>(
  (ref, workspaceId) => shownWithPractitioners(
    ref,
    workspaceId,
    ref.watch(sessionFeePortProvider).mine(workspaceId),
    (sent, keys) => [for (final s in sent) recordingMyFees(s, keys)],
  ),
  name: 'myFeeStatementsProvider',
);

/// Whether the signed-in person is offered their own fee statements. A confirmed statement with their lines says that they
/// are a teacher here; while that cannot be read, a teacher's right does, so that the page can say what failed.
final myFeesOfferedProvider = Provider.autoDispose<bool>((ref) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  if (!on.contains(WorkspaceFeature.sessions) || !on.contains(WorkspaceFeature.sessionFreelanceFees)) return false;
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return false;
  return switch (ref.watch(myFeeStatementsProvider(workspaceId))) {
    AsyncData(:final value) => value.isNotEmpty,
    AsyncError() => mayTeach(ref.watch(myPermissionsProvider)),
    _ => false,
  };
});

/// Reads again, through [invalidate], what a fee or a statement changed in [workspaceId]: the fees, the statements and the
/// bills.
void refreshFees(void Function(ProviderOrFamily provider) invalidate, String workspaceId) => <ProviderOrFamily>[
  sessionFeeRulesProvider,
  sessionFeeMonthProvider,
  supplierFeesProvider,
  feeOnConfirmProvider,
  myFeeStatementsProvider,
  purchasesProvider(workspaceId),
  payablesProvider(workspaceId),
  toPayProvider,
].forEach(invalidate);
