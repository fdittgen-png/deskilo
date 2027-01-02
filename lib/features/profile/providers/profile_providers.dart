// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/capture/capture_providers.dart';
import '../../../core/privacy/privacy_policy.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../auth/providers/auth_providers.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/my_profile_edits.dart';
import '../application/privacy_record_commands.dart';
import '../data/supabase_privacy_record_repository.dart';
import '../data/supabase_profile_repository.dart';
import '../domain/left_business.dart';
import '../domain/member_monogram.dart';
import '../domain/privacy_notice.dart';
import '../domain/privacy_records.dart';
import '../domain/profile.dart';
import '../domain/profile_repository.dart';
import '../domain/rights_request.dart';

export '../data/in_memory_privacy_record_repository.dart' show InMemoryPrivacyRecords;

part 'profile_providers.g.dart';

/// #2495 — the reader's name for core/capture's watermark, from the
/// profile; the composition root puts it in its scope's overrides.
final Override captureReaderNameFromProfile =
    captureReaderNameProvider.overrideWith(
  (ref) => ref.watch(myProfileProvider).value?.fullName ?? '',
);

/// #2564 -- MY row: profile, preferences, consent and rights live with the
/// root session (P), whatever workspace is selected.
@Riverpod(keepAlive: true)
ProfileRepository profileRepository(Ref ref) =>
    SupabaseProfileRepository(ref.watch(personalClientProvider));

/// #2564 -- OTHER members' rows (the directory projection and avatars) are
/// the selected workspace's (W): the same boundary on the host that holds
/// the space.
@Riverpod(keepAlive: true)
ProfileRepository memberProfileRepository(Ref ref) =>
    SupabaseProfileRepository(ref.watch(selectedWorkspaceClientProvider));

/// My own profile row (#223); null while signed out. Invalidated by the
/// WhatsApp editor after a successful save.
// The app router keeps listening to the consent gate for its lifetime.
/// #1823 — the writes My account makes about me (photo, invoice block).
/// #1914 — the notices that apply to the signed-in person in the current
/// space; [PrivacyNotices.none] signed out or when the server has none.
@Riverpod(keepAlive: true)
Future<PrivacyNotices> privacyNotices(Ref ref) async {
  final signedIn = ref.watch(authStateProvider).value != null;
  if (!signedIn) return PrivacyNotices.none;
  // #2564 — the space's notice is the host's that holds the space; without a
  // space, or while it cannot be read, only the installation notice of the
  // root session is asked.
  final workspaceId = await currentWorkspaceId(ref).onError((_, _) => null);
  final repository = workspaceId == null
      ? ref.read(profileRepositoryProvider)
      : ref.read(memberProfileRepositoryProvider);
  return repository.fetchPrivacyNotices(workspaceId);
}

/// Where the notice of the business of an id is read and acknowledged and requests to it are filed: the installation that
/// holds it, whichever business is open.
final profileRepositoryOfProvider = Provider.autoDispose.family<ProfileRepository, String>((ref, id) {
  final host = ref.watch(selectedWorkspaceHostProvider);
  return ref.watch(host == null || host.workspaceId == id ? memberProfileRepositoryProvider : profileRepositoryProvider);
}, name: 'profileRepositoryOfProvider');

/// The notices that apply to the person in the business of an id: its own beside the one of the installation.
final privacyNoticesOfProvider = FutureProvider.autoDispose.family<PrivacyNotices, String>((ref, id) async {
  if (ref.watch(authStateProvider).value == null) return PrivacyNotices.none;
  return ref.watch(profileRepositoryOfProvider(id)).fetchPrivacyNotices(id);
}, name: 'privacyNoticesOfProvider');

/// Whether the person owns the business of an id, for what an owner may not do before handing it over.
final ownsBusinessProvider = Provider.autoDispose.family<AsyncValue<bool>, String>(
  (ref, id) => ref.watch(myMemberOfProvider(id)).whenData((member) => member?.isOwner ?? false),
  name: 'ownsBusinessProvider',
);

/// Whether whoever leaves the business of an id goes on in the app: it is not the open one, and they have another. As long as
/// it is not known which one is open, the session ends, as it does for the open one.
final goesOnAfterLeavingProvider = Provider.autoDispose.family<bool, String>((ref, id) {
  final now = ref.watch(currentWorkspaceProvider);
  if (!now.hasValue) return false;
  if (now.value case final open?) return open.id != id;
  return ref.watch(myWorkspacesProvider).value?.any((w) => w.id != id) ?? false;
}, name: 'goesOnAfterLeavingProvider');

/// The businesses the person has left and that still keep something about them.
final myLeftBusinessesProvider = FutureProvider.autoDispose<List<LeftBusiness>>((ref) async {
  if (ref.watch(authStateProvider).value == null) return const [];
  return ref.watch(profileRepositoryProvider).fetchMyLeftBusinesses();
}, name: 'myLeftBusinessesProvider');

/// What erasing the person in the business of an id would remove, and what it keeps until when.
final myErasureInProvider = FutureProvider.autoDispose.family<ErasurePreview, String>(
  (ref, id) => ref.watch(profileRepositoryOfProvider(id)).previewMyErasure(id),
  name: 'myErasureInProvider',
);

/// #1915 — my rights requests, newest first.
@riverpod
Future<List<RightsRequest>> myRightsRequests(Ref ref) async {
  if (ref.watch(authStateProvider).value == null) return const [];
  return ref.read(profileRepositoryProvider).fetchMyRightsRequests();
}

/// #1914 — the version the consent gate asks for: the installation
/// notice the SERVER publishes, so an operator's new notice is the one
/// acknowledged; the shipped version while it loads or on an older
/// server.
@Riverpod(keepAlive: true)
String requiredPrivacyVersion(Ref ref) =>
    ref.watch(privacyNoticesProvider).value?.installation?.version ??
    kPrivacyPolicyVersion;

@riverpod
MyProfileEdits myProfileEdits(Ref ref) =>
    MyProfileEdits(ref.watch(profileRepositoryProvider));

@Riverpod(keepAlive: true)
Future<Profile?> myProfile(Ref ref) async {
  final signedIn = ref.watch(authStateProvider).value != null;
  if (!signedIn) return null;
  // #1514 — the seam. My own name, address, telephone number and
  // identity are personal data like anybody else's, and the settings
  // screens that print them are exactly what a support video films.
  // Watched BEFORE the gap (#1218).
  final recording = ref.watch(recordingPrivacyProvider);
  final profile = await ref.watch(profileRepositoryProvider).fetchMyProfile();
  if (profile == null || !recording) return profile;
  return recordingProfile(profile);
}

/// Bytes of the profile photo stored at [avatarPath] (0038), the path the
/// person's `Profile.avatarPath` names. Kept alive so a photo is fetched
/// once and reused across the directory, calendar and sheets; a new photo
/// has a new path, so it is fetched afresh. Callers only watch this for a
/// profile that names a photo.
@Riverpod(keepAlive: true)
Future<Uint8List?> memberAvatar(Ref ref, String avatarPath) async {
  // #1514 — a face identifies a person at least as well as the name
  // beside it. Filming mode shows the monogram every member without a
  // photograph already shows, so the plan, the directory and the kiosk
  // receipt carry nobody's likeness. The photograph is never fetched at
  // all, so it is not merely hidden.
  if (ref.watch(recordingPrivacyProvider)) return null;
  return ref.watch(memberProfileRepositoryProvider).fetchAvatarBytes(avatarPath);
}

/// #793 — the monogram each member's avatar shows, keyed by member id: the
/// auth user id is empty for everybody without an account.
///
/// Computed for the whole workspace at once, because uniqueness is a
/// property of the SET: no row can pick its own letters without knowing
/// what the others took. Empty while the feature is off or the member
/// list has not arrived — the avatar then falls back to the single first
/// letter it always drew, which is also the right answer for a face the
/// member list does not cover (a former member on an old message).
@riverpod
Map<String, String> memberMonograms(Ref ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.uniqueMonograms)) return const {};
  final members = ref.watch(workspaceMembersProvider).value ?? const <Member>[];
  final names = ref.watch(memberNamesProvider).value ?? const <String, String>{};
  return assignMonograms(
    {
      for (final member in members)
        if ((names[member.id] ?? '').trim().isNotEmpty)
          member.id: names[member.id]!,
    },
    // First come, first served: a member's letters never move because
    // somebody else joined later.
    order: {for (final member in members) member.id: member.joinedAt},
  );
}

/// The member the open business knows as the account given, for whoever holds
/// an account only (a badge at the kiosk). Null while the member list is not
/// read, and for an account the business does not count.
final memberIdOfAccountProvider = Provider.autoDispose.family<String?, String>((ref, userId) {
  final members = ref.watch(workspaceMembersProvider).value;
  return userId.isEmpty ? null : members?.where((m) => m.userId == userId).firstOrNull?.id;
});

/// One account/workspace context for private personal preferences (#1791).
@Riverpod(keepAlive: true)
({String? account, String? workspace}) personalPreferenceContext(Ref ref) => (
  account: ref.watch(currentAccountIdProvider),
  workspace: ref.watch(currentWorkspaceProvider).value?.id,
);

void invalidatePersonalPreferenceConsumers(Ref ref) {
  ref
    ..invalidate(myProfileProvider)
    ..invalidate(workspaceMembersProvider)
    ..invalidate(myMemberProvider);
}

/// #3278 — the space the personal data admin acts on: its id and its members
/// by name (the id stands in for a name not read yet). Null until a space is
/// open.
typedef PrivacyAdminSpace = ({
  String id,
  List<({String id, String name})> members,
});

final privacyAdminSpaceProvider =
    Provider.autoDispose<PrivacyAdminSpace?>((ref) {
  final id = ref.watch(currentWorkspaceProvider).value?.id;
  if (id == null) return null;
  final members =
      ref.watch(workspaceMembersProvider).value ?? const <Member>[];
  final names =
      ref.watch(memberNamesProvider).value ?? const <String, String>{};
  return (
    id: id,
    members: [for (final m in members) (id: m.id, name: names[m.id] ?? m.id)],
  );
});

/// #4534 -- the repository of the retention policies and data stores of the current business. The Demo overrides it.
final privacyRecordRepositoryProvider = Provider<PrivacyRecordRepository>(
  (ref) => SupabasePrivacyRecordRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4534 -- every retention policy of [workspaceId], active and retired.
final retentionPoliciesProvider = FutureProvider.autoDispose.family<List<RetentionPolicy>, String>(
  (ref, workspaceId) => ref.watch(privacyRecordRepositoryProvider).policies(workspaceId),
  retry: (_, _) => null,
  name: 'retentionPoliciesProvider',
);

/// #4534 -- every data store of [workspaceId], active and retired.
final privacyDataStoresProvider = FutureProvider.autoDispose.family<List<PrivacyDataStore>, String>(
  (ref, workspaceId) => ref.watch(privacyRecordRepositoryProvider).stores(workspaceId),
  retry: (_, _) => null,
  name: 'privacyDataStoresProvider',
);

/// #4534 -- what the owner does to the records.
final privacyRecordCommandsProvider = Provider<PrivacyRecordCommands>(
  (ref) => PrivacyRecordCommands(ref.watch(privacyRecordRepositoryProvider)),
);
