// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the active workspace and who I am in it: the repository's two halves (#2564), my workspaces, the default and the current one, its members and my own row (#1514 filmed as invented people), its features, my permissions and a managed profile's identity, and the platform owner's view of every workspace (#937).
// Re-exported by workspace_providers.dart, which every reader imports.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/context_client_providers.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/parties/joined_records.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/state/set_by_content.dart';
import '../../../core/storage/active_workspace_store.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../auth/providers/auth_providers.dart';
import '../application/start_workspace.dart';
import '../data/connected_space_reader.dart';
import '../data/supabase_workspace_repository.dart';
import '../domain/managed_identity_read.dart';
import '../domain/member.dart';
import '../domain/own_records.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_overview.dart';
import '../domain/workspace_permission.dart';
import '../domain/workspace_repository.dart';
import 'active_workspace_providers.dart';
import 'business_listing_seam.dart';
import 'operation_context_providers.dart';
import 'workspace_host_providers.dart';
import 'workspace_roles_providers.dart';
import 'workspace_schema_providers.dart';

part 'workspace_core_providers.g.dart';

/// #2495 — the enabled features' keys for core/help and core/privacy; the
/// composition root puts it in its scope's overrides.
final enabledFeatureKeysFromWorkspace = enabledFeatureKeysProvider.overrideWith(
  (ref) => {for (final f in ref.watch(enabledFeaturesSyncProvider)) f.dbKey},
);

/// #2564 O1 -- the OPERATIONS half: everything done to the selected
/// workspace (members, sites, rules, identity, documents, templates,
/// conversations, badges) runs on the verified host client of the captured
/// context. It is never the source of [currentWorkspace]: that reads
/// [workspaceListRepository], so the context does not depend on itself.
@Riverpod(keepAlive: true)
WorkspaceRepository workspaceRepository(Ref ref) =>
    SupabaseWorkspaceRepository(ref.watch(selectedWorkspaceClientProvider));

/// #2564 O1 -- the LIST half: which workspaces and memberships the person
/// has, the default workspace, creating or joining one and the platform
/// views. These belong to the installation the app is signed in to (the
/// root session), before any workspace is selected, and feed
/// [currentWorkspace].
@Riverpod(keepAlive: true)
WorkspaceRepository workspaceListRepository(Ref ref) =>
    SupabaseWorkspaceRepository(ref.watch(personalClientProvider));

/// #2562 -- how the workspaces of a connected installation are read, given
/// that installation's own pinned client.
@Riverpod(keepAlive: true)
ConnectedWorkspaceReader connectedWorkspaceReader(Ref ref) {
  final listing = ref.watch(businessListingProvider);
  return (client) async {
    final answered = listing?.call(client.rest.url, () => client.auth.currentUser?.id);
    final listed = await SupabaseWorkspaceRepository(client).fetchMyWorkspaces();
    answered?.call(listed);
    return listed;
  };
}

@Riverpod(keepAlive: true)
Future<List<Workspace>> myWorkspaces(Ref ref) async {
  final signedIn = ref.watch(authStateProvider).value != null;
  if (!signedIn) return const [];
  final auth = ref.watch(authRepositoryProvider);
  final answered = ref.watch(businessListingProvider)?.call('', () => auth.currentUserId);
  final listed = await ref.watch(workspaceListRepositoryProvider).fetchMyWorkspaces();
  answered?.call(listed);
  return listed;
}

/// #1654 — the signed-in account, for scoping a per-account device
/// preference (the Get started dismissal); null while signed out. Read
/// from the session, not from a membership row, so a membership that
/// could not be loaded still has an account to remember its answer for.
@Riverpod(keepAlive: true)
String? currentAccountId(Ref ref) => ref.watch(authStateProvider).hasValue
    ? ref.watch(authStateProvider).value
    : ref.watch(authRepositoryProvider).currentUserId;

/// Calls [changed] when another account takes the place of the one signed in. Call it from a provider's build.
///
/// Weak: the account exists wherever the app has a session, and a scope without one never changes it.
void onAccountChange(Ref ref, void Function() changed) => ref.listen(currentAccountIdProvider, weak: true, (before, after) {
  if (before != null && before != after) changed();
});

/// Whether the sign-in has answered with an account. [currentAccountId] may
/// name one before, from the stored session; [DefaultWorkspaceId] reads only
/// once this holds.
bool signInAnswered(Ref ref) => ref.read(authStateProvider).value != null;

/// Session state that belongs to one workspace (the floor browsed, a wizard
/// under way) starts over when the person moves from one workspace to
/// another, so nothing chosen in one is ever shown in the other. Call it
/// from the notifier's `build` with what resets it. Only a change from one
/// workspace to a DIFFERENT one counts: the id being read for the first
/// time, or read again, is not a switch.
void resetOnWorkspaceSwitch(Ref ref, void Function() reset) {
  ref.listen(activeWorkspaceIdProvider, (previous, next) {
    final before = previous?.value;
    final after = next.value;
    if (before != null && after != null && before != after) reset();
  });
}

/// The user-checked default profile (#322); null = none. Radio
/// semantics: checking one replaces the previous; re-checking the
/// current default clears it.
///
/// SERVER-FIRST since #458: the choice lives on the profile row, so it
/// survives reinstalls and follows the user across platforms. The
/// local store is demoted to an offline cache, written through on
/// every successful read and toggle.
@Riverpod(keepAlive: true)
class DefaultWorkspaceId extends _$DefaultWorkspaceId {
  @override
  Future<String?> build() async {
    final (account, store) = (ref.watch(currentAccountIdProvider), ref.watch(defaultWorkspaceStoreProvider));
    if (ref.watch(authStateProvider).value == null || account == null) return null;
    try {
      final server = await ref
          .watch(workspaceListRepositoryProvider)
          .fetchDefaultWorkspaceId();
      await store.write(account, server);
      return server;
    } on Object catch (e, st) {
      // Offline: the cached choice keeps working.
      TraceLogger.instance.warn(
          'workspace', 'default-workspace fetch failed — using cache',
          error: e, stackTrace: st);
      return store.read(account);
    }
  }

  Future<void> toggle(String workspaceId) async {
    final next = state.value == workspaceId ? null : workspaceId;
    await _write(next);
  }

  /// #996 — the default follows every switch; no toggle, no clearing.
  Future<void> set(String workspaceId) async {
    if (state.value == workspaceId) return;
    await _write(workspaceId);
  }

  /// Writes [next] on the profile row, then in the cache of the account that
  /// asked: one that signed in while it was written keeps its own default.
  Future<void> _write(String? next) async {
    final account = ref.read(currentAccountIdProvider);
    await ref
        .read(workspaceListRepositoryProvider)
        .setDefaultWorkspaceId(next);
    if (account != null) await ref.read(defaultWorkspaceStoreProvider).write(account, next);
    if (!ref.mounted || ref.read(currentAccountIdProvider) != account) return;
    state = AsyncData(next);
  }
}

/// The active workspace (profile).
@Riverpod(keepAlive: true)
Future<Workspace?> currentWorkspace(Ref ref) async {
  // #2562 -- a connected installation's workspace: its own pinned client.
  final split = ref.watch(selectedWorkspaceHostProvider);
  if (split != null) {
    final pool = ref.watch(connectedInstallationsProvider);
    final read = ref.watch(connectedWorkspaceReaderProvider);
    return readConnectedWorkspace(pool, read, split.source, split.workspaceId);
  }
  // #3102 -- both asked at once; ignore(): a failed choice is never unhandled.
  final choice = ref.watch(activeWorkspaceIdProvider.future)..ignore();
  final workspaces = await ref.watch(myWorkspacesProvider.future);
  if (workspaces.isEmpty) return null;
  final chosenId = await choice;
  return workspaces.where((w) => w.id == chosenId).firstOrNull ??
      workspaces.first;
}

/// The id of the open business, for a provider that needs nothing else of it: an
/// edit of the business's own row (its name, its address) then reads nothing
/// again. Call it from a provider's build, before the first await like a watch.
///
/// A change of business is said at once. The one of before stays the value of
/// [currentWorkspace] until the next one is read, which takes a request on a
/// connected installation; without the two listeners a list would pass its old
/// answer off as current for that long.
Future<String?> currentWorkspaceId(Ref ref) => currentWorkspacePart(ref, (w) => w?.id);

/// As [currentWorkspaceId], for a provider that needs a [part] of the business
/// more than its id: only an edit that changes the part, compared by value,
/// reads again.
Future<T> currentWorkspacePart<T>(Ref ref, T Function(Workspace? business) part) {
  // Weak: the choice and the account exist wherever [currentWorkspace] reads
  // them, and a scope that brings its own business has neither.
  ref
    ..listen(activeWorkspaceIdProvider, weak: true, (before, after) {
      final known = before != null && before.hasValue && after.hasValue;
      if (known && before.value != after.value) ref.invalidateSelf(asReload: true);
    })
    ..listen(currentAccountIdProvider, weak: true, (before, after) {
      if (before != null && before != after) ref.invalidateSelf(asReload: true);
    });
  // The selection only says that the part changed. Its own future is never
  // completed once the provider is disposed, which would leave a button that
  // reads an unwatched provider waiting for ever; the business's own is.
  ref.watch(currentWorkspaceProvider.selectAsync(part)).ignore();
  // Whoever awaits it still gets a failed read. Ignored for the time before:
  // a provider that awaits something else first has not taken it up yet.
  return ref.read(currentWorkspaceProvider.future).then(part)..ignore();
}

/// The id of the open business, for a provider that reads something kept on
/// the business's own row (its booking, billing or reminder rules, its
/// template, its words): every edit of the row reads it again, whoever made
/// it. A change of business is said at once, as [currentWorkspacePart] does.
Future<String?> currentWorkspaceRowId(Ref ref) {
  // A refresh, not a reload: the answer shown stays the settled one while it
  // is read again, so a form that is already filled does not wait. Any read of
  // the row counts, also an equal one: [Workspace] does not hold those rules.
  ref.listen(currentWorkspaceProvider, (before, after) {
    final readAgain = before != null && before.hasValue && before.isLoading && !after.isLoading && !after.hasError;
    if (readAgain && before.value?.id == after.value?.id) ref.invalidateSelf();
  });
  return currentWorkspaceId(ref);
}

/// #1449 — starting a workspace: what a creation needs before it is one,
/// and the request id that makes a retry the SAME creation.
/// #2562 C2c -- on the chosen host's pinned client, read per call.
@riverpod
WorkspaceStart workspaceStart(Ref ref) => switch (ref.watch(creationHostProvider)) {
      final host? => WorkspaceStart.on(() => SupabaseWorkspaceRepository(host.pin.client)),
      null => WorkspaceStart(ref.watch(workspaceListRepositoryProvider)),
    };

/// All memberships of the active workspace (owner management + event
/// decider computation, #107). A record joined into another is not among
/// them; a document of before finds it with `withJoined`. Who is only a
/// customer is not among them either; `withCustomers` looks one up.
// Shared by the persistent invoicing overview; workspace changes invalidate it.
@Riverpod(keepAlive: true)
Future<List<Member>> workspaceMembers(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare
  // `ref.watch` on the far side of an await throws outright if the
  // provider was disposed while the future was in flight, and it is
  // a dependency registration in any case.
  final repository = ref.watch(workspaceRepositoryProvider);
  final recording = _recordingOn(ref);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  final members = await repository.fetchMembers(workspaceId);
  // #1514 — the seam: the members list, the member page and every sheet
  // built from a Member show an invented person while filming mode is on.
  if (!recording) return ownRecordsOf(members);
  return ownRecordsOf([for (final member in members) recordingMember(member)]);
}

/// Which records of the open business were joined into which: from the members the reader has, and the reader's own that are
/// not among those. A read of either that brings the same joinings reads nothing again.
final joinedRecordsProvider = FutureProvider<JoinedRecords>((ref) async {
  // A change of business is said at once: the joinings of the one before are nobody's answer while the members are read.
  currentWorkspaceId(ref).ignore();
  // As [currentWorkspacePart]: watched for a change, answered by their own reads.
  ref.watch(workspaceMembersProvider.selectAsync((members) => members.joinedRecords)).ignore();
  // Heard and not selected: this one may still be open when the app closes, and a selection would then speak after its end.
  ref.listen(myJoinedRecordsProvider, (before, after) {
    final known = before?.value;
    if (known != null && after.hasValue && !after.isLoading && after.value != known) ref.invalidateSelf();
  });
  final members = ref.read(workspaceMembersProvider.future);
  final mine = ref.read(myJoinedRecordsProvider.future)..ignore();
  return (await members).joinedRecords.withAlso(await mine);
}, name: 'joinedRecordsProvider');

/// The records joined into the person's own membership, for whoever does not find them among the members: a customer's record
/// is shown to nobody but those who may read the customers. Those are not asked for, they have them already.
///
/// A read that fails is written to the trace and answers none, so the pages keep what the members say; the next time the
/// members are read again, as every "Try again" does, these are too.
@visibleForTesting
final myJoinedRecordsProvider = FutureProvider<JoinedRecords>((ref) async {
  ref.listen(workspaceMembersProvider, (before, after) {
    final readAgain = before != null && before.isLoading && (before.hasValue || before.hasError) && !after.isLoading;
    if (readAgain && !after.hasError) ref.invalidateSelf();
  });
  try {
    final repository = ref.watch(workspaceRepositoryProvider);
    ref.watch(myMemberProvider.selectAsync((me) => me?.id)).ignore();
    final member = ref.read(myMemberProvider.future)..ignore();
    final workspaceId = await currentWorkspaceId(ref);
    // the rights are those of the member's own row: before it is read nobody holds any
    if (workspaceId == null || await member == null || !ref.mounted) return JoinedRecords.none;
    final readsCustomers = myPermissionsProvider.select((rights) => rights.any(customerReadingRights.contains));
    ref.listen(readsCustomers, (_, _) => ref.invalidateSelf());
    if (ref.read(readsCustomers)) return JoinedRecords.none;
    return await repository.fetchMyJoinedRecords(workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'the records joined into my own were not read', error: e, stackTrace: st);
    return JoinedRecords.none;
  }
}, retry: (_, _) => null, name: 'myJoinedRecordsProvider');

/// #1514 — whether the active workspace is showing invented people, read
/// inline rather than through `recordingPrivacyProvider`: that provider is
/// built ON this file, and a file cannot import the library that imports
/// it without a cycle. The condition is the same one.
bool _recordingOn(Ref ref) => ref.watch(enabledFeaturesSyncProvider.select(
      (features) => features.contains(WorkspaceFeature.recordingPrivacy)));

/// All my membership rows across workspaces — one per profile (#89).
@Riverpod(keepAlive: true)
Future<List<Member>> myMemberships(Ref ref) async {
  final signedIn = ref.watch(authStateProvider).value != null;
  if (!signedIn) return const [];
  return ref.watch(workspaceListRepositoryProvider).fetchMyMembers();
}

/// Whether the person joined a business and waits to be let in, as far as the memberships are read already: asked at the
/// moment of a call, and never a reason to read them.
final waitsToBeLetInProvider = Provider.autoDispose.family<bool, String>((ref, workspaceId) =>
    ref.exists(myMembershipsProvider) &&
    (ref
            .read(myMembershipsProvider)
            .value
            ?.any((m) => m.workspaceId == workspaceId && m.status == MemberStatus.pending) ??
        false));

/// Features enabled for the active workspace (#146). Deriving from
/// [currentWorkspace] is what makes flags "apply on connect": switching
/// profiles (#89) or refetching workspaces recomputes the set with the
/// new workspace's flags — no extra plumbing. No workspace = defaults.
@Riverpod(keepAlive: true)
Future<Set<WorkspaceFeature>> enabledFeatures(Ref ref) async {
  final schema = ref.watch(currentWorkspaceSchemaProvider); // #3729 watched before the await
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  final flags = workspace?.featureFlags ?? platformFeaturesOnByDefault; // #2566
  return effectiveFeatures(
    resolveEnabledFeatures(flags),
    country: workspace?.countryCode, // #2454
    schema: schema, // #3729
    withoutNeeds: needsLeftOut(flags, schema),
  );
}

/// Sync convenience over [enabledFeatures] for build methods and router
/// redirects. While the workspace is still loading it falls back to ALL
/// registry defaults (everything ON) so the shell never flashes a
/// reduced tab bar.
@Riverpod(keepAlive: true)
Set<WorkspaceFeature> enabledFeaturesSync(Ref ref) =>
    // By content: an edit of the business gives an equal set anew, and the
    // lists that ask for a feature must not read again for that.
    SetByContent(
      ref.watch(enabledFeaturesProvider).value ??
          effectiveFeatures(resolveEnabledFeatures(platformFeaturesOnByDefault)),
    );

/// #513 — MY effective permissions under the workspace's role matrix.
/// The one client-side gate: screens ask for a permission, never for a
/// role flag. Falls back to {} while member/workspace load.
@Riverpod(keepAlive: true)
Set<WorkspacePermission> myPermissions(Ref ref) => SetByContent(
      // By content, as [enabledFeaturesSync].
      effectivePermissions(
        ref.watch(myMemberProvider).value,
        ref.watch(currentWorkspaceProvider).value,
        // #2085 — what the workspace's own roles add, as the server counts.
        custom: ref.watch(myRolePermissionsProvider),
      ),
    );

/// #2137 — I act on reservations as staff (book for others, check them
/// in, overrule, a whole level without the grant, their allowances): an
/// active admin or owner, or manageReservations through a role (0364).
@riverpod
bool actsForReservations(Ref ref) {
  final me = ref.watch(myMemberProvider).value;
  return me != null && me.status == MemberStatus.active && (me.canAdminister ||
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageReservations));
}

/// Workspace-wide developer mode (#419, 0081): admin/owner-set, applies
/// to EVERY member — gates the e-invoice test environments and the
/// Developer screen. Realtime (0080) pushes a flip to all devices live.
@Riverpod(keepAlive: true)
Future<bool> devMode(Ref ref) => currentWorkspacePart(ref, (w) => w?.devMode ?? false);

/// member id → email of the active workspace's members (#410). ADMIN
/// surface: short-circuits to {} for viewers who cannot administer (no
/// wasted RPC) — and the server enforces the same gate regardless.
@riverpod
Future<Map<String, String>> memberEmails(Ref ref) async {
  final repository = ref.watch(workspaceRepositoryProvider);
  final meAnswer = ref.watch(myMemberProvider.future)..ignore();
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  final me = await meAnswer;
  if (!(me?.canAdminister ?? false)) return const {};
  final emails = await repository.fetchMemberEmails(workspaceId);
  // #970 — demo mode blurs these addresses wherever they are printed.
  return emails;
}

/// The signed-in user's membership (roles!) in the active workspace.
@Riverpod(keepAlive: true)
Future<Member?> myMember(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap.
  final repository = ref.watch(workspaceRepositoryProvider);
  final recording = _recordingOn(ref);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return null;
  final mine = await repository.fetchMyMember(workspaceId);
  // #1514 — the seam. My own row carries my addressee line like anybody
  // else's, and my own profile is what a support video films first.
  return mine == null || !recording ? mine : recordingMember(mine);
}

/// The person's own membership of the business [id], open or not; null where they have none.
final myMemberOfProvider = FutureProvider.autoDispose.family<Member?, String>((ref, id) async {
  // the open business may live on a connected installation, which the list of memberships does not name
  final open = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
  if (open == id) return ref.watch(myMemberProvider.future);
  final mine = await ref.watch(myMembershipsProvider.future);
  return mine.where((member) => member.workspaceId == id).firstOrNull;
}, name: 'myMemberOfProvider');

/// #915 — one managed profile's identity, from behind the access rule.
///
/// Reading it is an ACCESS: the server refuses when the rule does not
/// name the caller, and writes the read down when it does, so the person
/// sees who looked once they claim the profile. That is why this is a
/// call and not a field on the member row — the row carries only the
/// name a co-member legitimately sees.
///
/// #1561 — a refusal reads as refused; any other failure stays an error,
/// so no form opens blank on a dropped connection and saves the blanks.
@riverpod
Future<ManagedIdentityRead> managedIdentity(Ref ref, String memberId) async {
  if (memberId.isEmpty) return const ManagedIdentityRead.refused();
  final recording = _recordingOn(ref);
  try {
    final identity =
        await ref.watch(workspaceRepositoryProvider).managedIdentityOf(memberId);
    // #1514 — the seam. This is the one identity a recording is most
    // likely to open, because it is the whole contact block on one
    // screen. The form that edits it refuses to save while filming mode
    // is on, or it would write the invented person back.
    return ManagedIdentityRead.loaded(
      recording ? recordingIdentity(memberId, identity) : identity,
    );
  } catch (e, st) {
    // Refused is a legitimate answer, not a failure to report: an admin
    // the rule does not name simply does not see the contact details.
    if (knownRefusalOf(e) != KnownRefusal.permission) rethrow;
    TraceLogger.instance.warn('workspace', 'managed identity refused',
        error: e, stackTrace: st);
    return const ManagedIdentityRead.refused();
  }
}

/// #937 — whether the signed-in user operates the deployment.
@riverpod
Future<bool> isPlatformOwner(Ref ref) async {
  final signedIn = ref.watch(authStateProvider).value != null;
  if (!signedIn) return false;
  return ref.watch(workspaceListRepositoryProvider).isPlatformOwner();
}

/// #937 — every workspace in the database; empty for anyone who is not
/// the platform owner (the RPC would refuse, so it is not even asked).
@riverpod
Future<List<WorkspaceOverview>> allWorkspaces(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap.
  final repository = ref.watch(workspaceListRepositoryProvider);
  if (!(await ref.watch(isPlatformOwnerProvider.future))) return const [];
  return repository.fetchAllWorkspaces();
}

/// Whether this person has the invoicing pages to work on: invoicing is on
/// and they may issue invoices.
final issuesInvoicesProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
);
