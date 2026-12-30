// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — how the active workspace's members are shown: their names and
// the profile each caller may read of them. Both are read of the
// workspace's members by almost every feature; kept here, and re-exported
// by workspace_providers.dart, so a feature that knows the workspace
// imports neither the reservations nor the members feature to print a
// name or a face.
//
// Beside them the same members as the server sent them, for what is no page: a printed document, an export, a note that
// is stored. While the app is not being filmed those are the very reads the pages use, so nothing is asked twice.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/lifecycle/app_foreground.dart';
import '../../../core/presence/presence_rules.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../profile/domain/profile.dart';
import '../../profile/providers/profile_providers.dart';
import '../domain/member.dart';
import '../domain/workspace_permission.dart';
import 'workspace_providers.dart';

part 'member_display_providers.g.dart';

/// The ids of the members and of the customers without an account, as far as they
/// are read: nobody can write to them, and they cannot confirm anything.
final membersWithoutAccountProvider = Provider.autoDispose<Set<String>>(
  (ref) => switch (ref.watch(workspaceMembersProvider)) {
    AsyncData(:final value) => {
      for (final m in value.withCustomers)
        if (m.isManaged) m.id,
    },
    _ => const {},
  },
);

/// Where names come from for members whose own row carries none: the sources the features add, wired by the app; none
/// until it does. Each is called with the ref before anything is waited for, so what the names depend on is heard from
/// the start; the reader it gives back answers member id → name for a business.
final memberNameSourcesProvider = Provider<List<Future<Map<String, String>> Function(String workspaceId) Function(Ref ref)>>(
  (ref) => const [],
);

/// What [read] answers for [workspaceId]; nothing, and a trace, when it cannot be read: the members keep their names.
Future<Map<String, String>> _namesFrom(
  Future<Map<String, String>> Function(String workspaceId) read,
  String workspaceId,
) async {
  try {
    return await read(workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('members', 'a source of member names could not be read', error: e, stackTrace: st);
    return const {};
  }
}

/// member id → display name for the active workspace: the member's own name,
/// else the one a wired source knows it by.
@Riverpod(keepAlive: true)
Future<Map<String, String>> memberNames(Ref ref) async {
  // #1514 — the seam. Every name the plan, the calendar, the week grid
  // and the kiosk print comes through here, so while filming mode is on
  // none of them can print a real one. Watched BEFORE the gap (#1218).
  final recording = ref.watch(recordingPrivacyProvider);
  final names = await _readMemberNames(ref);
  if (!recording) return names;
  return {
    for (final entry in names.entries)
      entry.key: recordingName(entry.key, entry.value),
  };
}

/// The names of the active workspace's members as the server and the wired sources send them. A page reads
/// [memberNamesProvider]; what is printed, exported or stored reads memberNamesAsSentProvider.
Future<Map<String, String>> _readMemberNames(Ref ref) async {
  final readers = [for (final source in ref.watch(memberNameSourcesProvider)) source(ref)];
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null || !ref.mounted) return const {};
  // asked beside the members, not after them: the names wait for the slower read only
  final added = [
    for (final read in readers) _namesFrom(read, workspaceId),
  ];
  final names = {...await repository.fetchMemberNames(workspaceId)};
  for (final more in await Future.wait(added)) {
    for (final MapEntry(:key, :value) in more.entries) {
      // a source fills a gap; the name a member goes by stands
      if ((names[key] ?? '').trim().isEmpty && value.trim().isNotEmpty) names[key] = value;
    }
  }
  return names;
}

/// user id → profile for the active workspace's members (#224): the
/// directory derives statuses from `last_seen_at` and shows the WhatsApp
/// button for shared numbers. #1833: each profile is the projection the
/// caller may read in this space — the community fields for a space
/// mate, the printed identity only with `viewPersonalData` or
/// `issueInvoices` (invoices, letters, the Excel export).
@riverpod
Future<Map<String, Profile>> memberProfiles(Ref ref) async {
  // #1514 — the seam. The directory is the densest personal page in the
  // app: names, status lines, WhatsApp numbers and photographs, all at
  // once. Watched BEFORE the gap (#1218).
  final recording = ref.watch(recordingPrivacyProvider);
  // #3123 — presence is no longer pushed (the heartbeat writes the
  // unpublished presence table): while the directory is in front, its
  // profiles refresh once per heartbeat interval, so an online dot lags a
  // beat at most.
  if (ref.watch(appForegroundProvider)) {
    final refresh = Timer(PresenceRules.heartbeatInterval, ref.invalidateSelf);
    ref.onDispose(refresh.cancel);
  }
  final profiles = await _readMemberProfiles(ref);
  // Filming mode replaces the people and keeps the page.
  return {for (final MapEntry(:key, :value) in profiles.entries) key: recording ? recordingProfile(value) : value};
}

/// The profiles of the active workspace's members by user id, as the server sends them. A page reads
/// [memberProfilesProvider]; what is printed or sent reads memberProfilesAsSentProvider.
Future<Map<String, Profile>> _readMemberProfiles(Ref ref) async {
  final repository = ref.watch(memberProfileRepositoryProvider);
  final members = await ref.watch(workspaceMembersProvider.future);
  // A managed member (#962) has no account and therefore no profile;
  // its empty user id must never reach the query, where PostgREST
  // rejects the whole request over one malformed uuid.
  final ids = accountIdsOf(members);
  if (ids.isEmpty) return const {};
  // #1833 — asked as members of the space these ids came from: what the
  // caller may read of a person depends on their rights in THAT space.
  final profiles = await repository.fetchProfiles(members.first.workspaceId, ids);
  return {for (final p in profiles) p.id: p};
}

/// The members' names as sent, read only while the app is being filmed.
final _filmedNamesProvider = FutureProvider.autoDispose<Map<String, String>>((ref) {
  // a document reads it once and listens to nothing: it stays until filming ends
  if (ref.watch(recordingPrivacyProvider)) ref.keepAlive();
  return _readMemberNames(ref);
}, name: '_filmedNamesProvider');

/// The members' profiles as sent, read only while the app is being filmed.
final _filmedProfilesProvider = FutureProvider.autoDispose<Map<String, Profile>>((ref) {
  // as the names above
  if (ref.watch(recordingPrivacyProvider)) ref.keepAlive();
  return _readMemberProfiles(ref);
}, name: '_filmedProfilesProvider');

/// The reads of the members' names, those of the pages and those as sent. An action that asks for the names again, a
/// Retry or a member just added, invalidates them all: each keeps its answer, a failure too.
final memberNameReads = <ProviderOrFamily>[memberNamesProvider, _filmedNamesProvider];

/// The same for the members' profiles.
final memberProfileReads = <ProviderOrFamily>[memberProfilesProvider, _filmedProfilesProvider];

/// member id -> true name, for a document, an export or a stored note.
final memberNamesAsSentProvider = Provider.autoDispose<Future<Map<String, String>>>(
  (ref) => ref.watch(ref.watch(recordingPrivacyProvider) ? _filmedNamesProvider.future : memberNamesProvider.future),
);

/// user id -> true profile, awaited before a document is drawn.
final memberProfilesAsSentProvider = Provider.autoDispose<Future<Map<String, Profile>>>(
  (ref) =>
      ref.watch(ref.watch(recordingPrivacyProvider) ? _filmedProfilesProvider.future : memberProfilesProvider.future),
);

/// The same profiles as far as they are read, for a document drawn after [memberProfilesAsSentProvider] answered.
final memberProfilesReadAsSentProvider = Provider.autoDispose<AsyncValue<Map<String, Profile>>>(
  // an answer kept from before recording was switched is not the true one: it is left out until the new one is there
  (ref) => ref.watch(recordingPrivacyProvider)
      ? ref.watch(_filmedProfilesProvider)
      : ref.watch(memberProfilesProvider).unwrapPrevious(),
);

/// One member's profile, read once: for a page that names a person and has no use for the refresh [memberProfiles]
/// keeps for the online dots. Null when the member has no account or the profile may not be read; while recording,
/// the invented person's.
final memberProfileOnceProvider = FutureProvider.autoDispose.family<Profile?, String>((ref, memberId) async {
  final recording = ref.watch(recordingPrivacyProvider);
  final repository = ref.watch(memberProfileRepositoryProvider);
  final member = (await ref.watch(workspaceMembersProvider.future)).where((m) => m.id == memberId).firstOrNull;
  if (member == null || member.userId.isEmpty) return null;
  final profile = (await repository.fetchProfiles(member.workspaceId, [member.userId])).firstOrNull;
  return profile == null || !recording ? profile : recordingProfile(profile);
}, retry: (_, _) => null, name: 'memberProfileOnceProvider');

/// #3853 — the name of the member whose account is [userId] in the active
/// workspace, as the names above print it; empty when no member has it.
@riverpod
Future<String> accountMemberName(Ref ref, String userId) async {
  // Asked before the wait: the page may be left while the members are read.
  final namesAnswer = ref.watch(memberNamesProvider.future)..ignore();
  final members = await ref.watch(workspaceMembersProvider.future);
  final names = await namesAnswer;
  for (final m in members) {
    if (m.userId == userId) return names[m.id] ?? '';
  }
  return '';
}

/// #3853 — whether the person may issue invoices in the active workspace.
@riverpod
bool mayIssueInvoices(Ref ref) =>
    ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);

/// #3637 -- whether the person manages the billing in the active workspace (late deposits are settled by them).
final mayManageBillingProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling),
);

/// Whether the person may change the legal identity of the active workspace: the right its page asks at the door.
final mayChangeLegalIdentityProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings),
);

/// Whether the person may change the settings of the active workspace, its lists of choices among them.
final mayChangeSettingsProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings),
);

/// Whether the person may keep the purchases of the active workspace, its suppliers among them.
final mayManagePurchasesProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases),
);

/// Whether the person may see the goods of the active workspace, or change them.
final maySeeStockProvider = Provider<bool>((ref) {
  final held = ref.watch(myPermissionsProvider);
  return held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock);
});

/// Whether the person may manage the catalogue of items and services in the active workspace.
final mayManageServicesProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices),
);

/// #4643 -- whether the person may manage the billing customers in the active workspace.
final mayManageBillingCustomersProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBillingCustomers),
);

/// #4655 -- whether the person reads the finances in the active workspace (the VAT declarations page opens to them).
final mayViewFinancesProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewFinances),
);

/// #4857 -- whether the viewer reads every purchase of the business, as the server's policy grants it (finances or
/// purchases rights); anyone else reads only the purchases they submitted.
final maySeeAllPurchasesProvider = Provider<bool>((ref) {
  final rights = ref.watch(myPermissionsProvider);
  return rights.contains(WorkspacePermission.viewFinances) || rights.contains(WorkspacePermission.managePurchases);
});
