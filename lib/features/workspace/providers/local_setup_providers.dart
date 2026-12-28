// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../application/template_compare.dart' show templateInspectionProvider;
import '../data/supabase_local_setup_repository.dart';
import '../domain/local_setup.dart';
import '../domain/setup_journey.dart';
import '../domain/setup_status.dart';
import '../domain/workspace_readiness.dart';
import 'attention_changes.dart';
import 'workspace_providers.dart';

part 'local_setup_providers.g.dart';

/// #1656 group 5 — the local setup a template needs and a space lacks.
@Riverpod(keepAlive: true)
LocalSetupRepository localSetupRepository(Ref ref) =>
    SupabaseLocalSetupRepository(ref.watch(selectedWorkspaceClientProvider));

@riverpod
Future<List<LocalSlot>> templateLocalNeeds(Ref ref, String templateId) async {
  // The server names the services without saying what they are; what the template holds says it.
  final holds = ref.watch(templateInspectionProvider(templateId).future)..ignore();
  final needs = await ref.watch(localSetupRepositoryProvider).templateNeeds(templateId);
  if (!needs.any((s) => s.kind == LocalSlotKind.classTeacher)) return needs;
  final held = await holds;
  final forms = {for (final f in held.fields) if (f.id == 'tables.services[].offered_as') f.value};
  final appointments = forms.isNotEmpty && forms.every((f) => f == 'appointment');
  return [
    for (final s in needs)
      if (appointments && s.kind == LocalSlotKind.classTeacher) s.forAppointments() else s,
  ];
}

/// Only the slots still to fill, required first.
@riverpod
Future<List<LocalSlot>> workspaceLocalGaps(Ref ref, String workspaceId) async {
  final all = await ref
      .watch(localSetupRepositoryProvider)
      .readiness(workspaceId);
  return [
    for (final s in all)
      if (s.filled == false && s.kind != LocalSlotKind.unknown) s,
  ]..sort((a, b) => (b.required ? 1 : 0) - (a.required ? 1 : 0));
}

/// #1658 — every local slot the space's switched-on features need,
/// filled or not: what a space applying its template will need too.
@riverpod
Future<List<LocalSlot>> workspaceLocalSlots(Ref ref, String workspaceId) async => [
  for (final s in await ref.watch(localSetupRepositoryProvider).readiness(workspaceId))
    if (s.kind != LocalSlotKind.unknown) s,
];

/// #2869 — the setup guide's status: every step and the four milestones.
@riverpod
Future<SetupStatus> workspaceSetupStatus(Ref ref, String workspaceId) async {
  final repository = ref.watch(localSetupRepositoryProvider);
  // Reaching the goal is no save of the setup: the first invoice or the first
  // booking is what ends the banner. Both are heard while the status is read,
  // since nobody knows the goal yet; then only the one of the goal ahead, so a
  // busy business does not read its setup again with every document.
  var heard = {for (final goal in SetupGoal.values) _tableOf(goal)};
  for (final table in heard) {
    ref.listen(attentionChangeProvider(table), (_, _) {
      if (heard.contains(table)) ref.invalidateSelf();
    });
  }
  final status = await repository.setupStatus(workspaceId);
  heard = {
    if (status.firstGoal case final first? when !first.reached) _tableOf(first.goal),
  };
  // Whoever asked, a page of the setup or What needs you, the answer kept
  // before no longer stands; What needs you marks it again from this one.
  if (ref.mounted) ref.read(finishedSetupProvider).known = false;
  return status;
}

/// Asks the server again how far the setup of [workspaceId] is: after a check
/// that failed, and once a person is back from a page of another feature.
void readSetupAgain(ProviderContainer container, String workspaceId) =>
    container.invalidate(workspaceSetupStatusProvider(workspaceId));

/// The table a row is added to when [goal] is reached. The live updates carry no sign of the last two yet: the guide reads
/// them when it is opened, pulled, or come back to.
String _tableOf(SetupGoal goal) => switch (goal) {
  SetupGoal.invoice || SetupGoal.membershipFee => 'invoices',
  SetupGoal.placeBooking || SetupGoal.classBooking || SetupGoal.appointment => 'reservations',
  SetupGoal.quote => 'customer_quotes',
  SetupGoal.time => 'project_entries',
};

/// Whether the open business's setup is known to be finished, so What needs
/// you stops asking the server for a status that has nothing left to say.
class FinishedSetup {
  /// True once an answer said finished; false again when the status is read
  /// anew, as a page of the setup does when it is opened.
  bool known = false;
}

/// The [FinishedSetup] of the open business: a new one, not known yet, for
/// each business and each set of features, since a function switched on can
/// bring steps of its own.
final finishedSetupProvider = Provider<FinishedSetup>((ref) {
  ref
    ..watch(currentWorkspaceProvider.select((w) => w.value?.id))
    ..watch(enabledFeaturesSyncProvider.select(Object.hashAllUnordered));
  return FinishedSetup();
});

/// #1636 — every setup section of the space, in the server's order.
@riverpod
Future<List<ReadinessSection>> workspaceReadiness(Ref ref, String workspaceId) =>
    ref.watch(localSetupRepositoryProvider).sections(workspaceId);

/// #2868 — the answers and levels saved for the space, or null.
@riverpod
Future<SetupJourney?> setupJourney(Ref ref, String workspaceId) =>
    ref.watch(localSetupRepositoryProvider).setupJourney(workspaceId);

/// The invoices issued from a site that needs a business of its own, as far as they were read; null when this server
/// has no such list or the reader may not see it.
@riverpod
class ForeignSiteInvoices extends _$ForeignSiteInvoices {
  @override
  Future<ForeignSiteInvoicePage?> build(String workspaceId) =>
      ref.watch(localSetupRepositoryProvider).foreignSiteInvoices(workspaceId);

  /// Reads the next page and adds it; a failed read throws and leaves what was read.
  Future<void> more() async {
    final read = state.value;
    if (read == null || read.next == null) return;
    final later = await ref.read(localSetupRepositoryProvider).foreignSiteInvoices(workspaceId, before: read.next);
    if (!ref.mounted || later == null) return;
    state = AsyncData(read.followedBy(later));
  }
}
