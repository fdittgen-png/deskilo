// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/invoice_queries.dart' show InvoicePreview, LeftMonth, MonthPreviews, monthPreviewBatch;
import '../domain/invoicing_wizard.dart';
import 'money_providers.dart';

part 'invoicing_wizard_providers.g.dart';

/// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
/// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
/// people at a time. A member whose bill failed is left out and traced, never
/// a blocked run; a request that fails is the failure of the read, which the
/// wizard says with Try again.
@riverpod
Future<MonthPreviews> wizardPreviews(Ref ref, String period) async {
  final repo = ref.watch(invoiceQueriesProvider);
  final membersAnswer = ref.watch(workspaceMembersProvider.future)..ignore();
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const (bills: <String, InvoicePreview>{}, failed: <String>{}, left: <LeftMonth>[]);
  final ids = [
    for (final m in await membersAnswer)
      if (m.status == MemberStatus.active && !m.isKiosk) m.id,
  ];
  final out = <String, InvoicePreview>{};
  final failed = <String>{};
  var left = const <LeftMonth>[];
  // once also without a member: the answer names who left and still owes the month
  for (var at = 0; at == 0 || at < ids.length; at += monthPreviewBatch) {
    final batch = ids.skip(at).take(monthPreviewBatch).toList();
    final month = await repo.previewMonth(workspaceId: workspaceId, period: period, memberIds: batch);
    left = [for (final l in month.left) if (!ids.contains(l.memberId)) l];
    failed.addAll(month.failed);
    final leftFailed = left.where((l) => l.bill == null).length;
    if (month.failed.isNotEmpty || leftFailed > 0) {
      TraceLogger.instance.warn('money', 'wizard: ${month.failed.length} of ${batch.length} bills failed, and $leftFailed of who left');
    }
    for (final id in batch) {
      if (!month.failed.contains(id)) out[id] = month.bills[id] ?? (lines: const [], totalCents: 0);
    }
  }
  return (bills: out, failed: failed, left: left);
}

/// #827 — the wizard's session: the run, the step, the tally. Kept
/// alive so a sheet opened from a step (a match, a settlement) returns
/// to the same place with the same numbers.
@Riverpod(keepAlive: true)
class InvoicingWizardController extends _$InvoicingWizardController {
  @override
  WizardState build() {
    // Bound to the workspace it was made in: a switch starts it over.
    resetOnWorkspaceSwitch(ref, () => state = const WizardState());
    return const WizardState();
  }

  /// A fresh run: step one, an empty tally.
  void start(WizardRun run) => state = WizardState(run: run);

  void setRun(WizardRun run) => state = state.copyWith(run: run);

  void goTo(WizardStep step) => state = state.copyWith(
        step: step,
        visited: {...state.visited, step},
      );

  void next() {
    final i = WizardStep.values.indexOf(state.step);
    if (i + 1 < WizardStep.values.length) goTo(WizardStep.values[i + 1]);
  }

  void back() {
    final i = WizardStep.values.indexOf(state.step);
    if (i > 0) goTo(WizardStep.values[i - 1]);
  }

  /// Counts one more of something the person just did.
  void bump(WizardTally Function(WizardTally tally) change) =>
      state = state.copyWith(tally: change(state.tally));
}
