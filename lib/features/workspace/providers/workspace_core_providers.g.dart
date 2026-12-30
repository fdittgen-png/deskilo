// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_core_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #2564 O1 -- the OPERATIONS half: everything done to the selected
/// workspace (members, sites, rules, identity, documents, templates,
/// conversations, badges) runs on the verified host client of the captured
/// context. It is never the source of [currentWorkspace]: that reads
/// [workspaceListRepository], so the context does not depend on itself.

@ProviderFor(workspaceRepository)
final workspaceRepositoryProvider = WorkspaceRepositoryProvider._();

/// #2564 O1 -- the OPERATIONS half: everything done to the selected
/// workspace (members, sites, rules, identity, documents, templates,
/// conversations, badges) runs on the verified host client of the captured
/// context. It is never the source of [currentWorkspace]: that reads
/// [workspaceListRepository], so the context does not depend on itself.

final class WorkspaceRepositoryProvider
    extends
        $FunctionalProvider<
          WorkspaceRepository,
          WorkspaceRepository,
          WorkspaceRepository
        >
    with $Provider<WorkspaceRepository> {
  /// #2564 O1 -- the OPERATIONS half: everything done to the selected
  /// workspace (members, sites, rules, identity, documents, templates,
  /// conversations, badges) runs on the verified host client of the captured
  /// context. It is never the source of [currentWorkspace]: that reads
  /// [workspaceListRepository], so the context does not depend on itself.
  WorkspaceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceRepositoryHash();

  @$internal
  @override
  $ProviderElement<WorkspaceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  WorkspaceRepository create(Ref ref) {
    return workspaceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkspaceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkspaceRepository>(value),
    );
  }
}

String _$workspaceRepositoryHash() =>
    r'bf6a69ad9a473c655c4ce9a7ea36d5cc2832dd23';

/// #2564 O1 -- the LIST half: which workspaces and memberships the person
/// has, the default workspace, creating or joining one and the platform
/// views. These belong to the installation the app is signed in to (the
/// root session), before any workspace is selected, and feed
/// [currentWorkspace].

@ProviderFor(workspaceListRepository)
final workspaceListRepositoryProvider = WorkspaceListRepositoryProvider._();

/// #2564 O1 -- the LIST half: which workspaces and memberships the person
/// has, the default workspace, creating or joining one and the platform
/// views. These belong to the installation the app is signed in to (the
/// root session), before any workspace is selected, and feed
/// [currentWorkspace].

final class WorkspaceListRepositoryProvider
    extends
        $FunctionalProvider<
          WorkspaceRepository,
          WorkspaceRepository,
          WorkspaceRepository
        >
    with $Provider<WorkspaceRepository> {
  /// #2564 O1 -- the LIST half: which workspaces and memberships the person
  /// has, the default workspace, creating or joining one and the platform
  /// views. These belong to the installation the app is signed in to (the
  /// root session), before any workspace is selected, and feed
  /// [currentWorkspace].
  WorkspaceListRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceListRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceListRepositoryHash();

  @$internal
  @override
  $ProviderElement<WorkspaceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  WorkspaceRepository create(Ref ref) {
    return workspaceListRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkspaceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkspaceRepository>(value),
    );
  }
}

String _$workspaceListRepositoryHash() =>
    r'729e1db58c961bdd68df3883d8f465980f04dee9';

/// #2562 -- how the workspaces of a connected installation are read, given
/// that installation's own pinned client.

@ProviderFor(connectedWorkspaceReader)
final connectedWorkspaceReaderProvider = ConnectedWorkspaceReaderProvider._();

/// #2562 -- how the workspaces of a connected installation are read, given
/// that installation's own pinned client.

final class ConnectedWorkspaceReaderProvider
    extends
        $FunctionalProvider<
          ConnectedWorkspaceReader,
          ConnectedWorkspaceReader,
          ConnectedWorkspaceReader
        >
    with $Provider<ConnectedWorkspaceReader> {
  /// #2562 -- how the workspaces of a connected installation are read, given
  /// that installation's own pinned client.
  ConnectedWorkspaceReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectedWorkspaceReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectedWorkspaceReaderHash();

  @$internal
  @override
  $ProviderElement<ConnectedWorkspaceReader> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ConnectedWorkspaceReader create(Ref ref) {
    return connectedWorkspaceReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectedWorkspaceReader value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectedWorkspaceReader>(value),
    );
  }
}

String _$connectedWorkspaceReaderHash() =>
    r'056fdc94ae91a6efaea2b7aa89dc33e76ee1fbd6';

@ProviderFor(myWorkspaces)
final myWorkspacesProvider = MyWorkspacesProvider._();

final class MyWorkspacesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Workspace>>,
          List<Workspace>,
          FutureOr<List<Workspace>>
        >
    with $FutureModifier<List<Workspace>>, $FutureProvider<List<Workspace>> {
  MyWorkspacesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myWorkspacesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myWorkspacesHash();

  @$internal
  @override
  $FutureProviderElement<List<Workspace>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Workspace>> create(Ref ref) {
    return myWorkspaces(ref);
  }
}

String _$myWorkspacesHash() => r'cd164b64e50899d01ca7831ca8f0da744f40636c';

/// #1654 — the signed-in account, for scoping a per-account device
/// preference (the Get started dismissal); null while signed out. Read
/// from the session, not from a membership row, so a membership that
/// could not be loaded still has an account to remember its answer for.

@ProviderFor(currentAccountId)
final currentAccountIdProvider = CurrentAccountIdProvider._();

/// #1654 — the signed-in account, for scoping a per-account device
/// preference (the Get started dismissal); null while signed out. Read
/// from the session, not from a membership row, so a membership that
/// could not be loaded still has an account to remember its answer for.

final class CurrentAccountIdProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// #1654 — the signed-in account, for scoping a per-account device
  /// preference (the Get started dismissal); null while signed out. Read
  /// from the session, not from a membership row, so a membership that
  /// could not be loaded still has an account to remember its answer for.
  CurrentAccountIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentAccountIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentAccountIdHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentAccountId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentAccountIdHash() => r'0e58676f400e0be2643ef2cd4e24f43767217634';

/// The user-checked default profile (#322); null = none. Radio
/// semantics: checking one replaces the previous; re-checking the
/// current default clears it.
///
/// SERVER-FIRST since #458: the choice lives on the profile row, so it
/// survives reinstalls and follows the user across platforms. The
/// local store is demoted to an offline cache, written through on
/// every successful read and toggle.

@ProviderFor(DefaultWorkspaceId)
final defaultWorkspaceIdProvider = DefaultWorkspaceIdProvider._();

/// The user-checked default profile (#322); null = none. Radio
/// semantics: checking one replaces the previous; re-checking the
/// current default clears it.
///
/// SERVER-FIRST since #458: the choice lives on the profile row, so it
/// survives reinstalls and follows the user across platforms. The
/// local store is demoted to an offline cache, written through on
/// every successful read and toggle.
final class DefaultWorkspaceIdProvider
    extends $AsyncNotifierProvider<DefaultWorkspaceId, String?> {
  /// The user-checked default profile (#322); null = none. Radio
  /// semantics: checking one replaces the previous; re-checking the
  /// current default clears it.
  ///
  /// SERVER-FIRST since #458: the choice lives on the profile row, so it
  /// survives reinstalls and follows the user across platforms. The
  /// local store is demoted to an offline cache, written through on
  /// every successful read and toggle.
  DefaultWorkspaceIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'defaultWorkspaceIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$defaultWorkspaceIdHash();

  @$internal
  @override
  DefaultWorkspaceId create() => DefaultWorkspaceId();
}

String _$defaultWorkspaceIdHash() =>
    r'e3c6fbf697ba4ee9bb2a86f6493956f2ce20a577';

/// The user-checked default profile (#322); null = none. Radio
/// semantics: checking one replaces the previous; re-checking the
/// current default clears it.
///
/// SERVER-FIRST since #458: the choice lives on the profile row, so it
/// survives reinstalls and follows the user across platforms. The
/// local store is demoted to an offline cache, written through on
/// every successful read and toggle.

abstract class _$DefaultWorkspaceId extends $AsyncNotifier<String?> {
  FutureOr<String?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<String?>, String?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<String?>, String?>,
              AsyncValue<String?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The active workspace (profile).

@ProviderFor(currentWorkspace)
final currentWorkspaceProvider = CurrentWorkspaceProvider._();

/// The active workspace (profile).

final class CurrentWorkspaceProvider
    extends
        $FunctionalProvider<
          AsyncValue<Workspace?>,
          Workspace?,
          FutureOr<Workspace?>
        >
    with $FutureModifier<Workspace?>, $FutureProvider<Workspace?> {
  /// The active workspace (profile).
  CurrentWorkspaceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentWorkspaceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentWorkspaceHash();

  @$internal
  @override
  $FutureProviderElement<Workspace?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Workspace?> create(Ref ref) {
    return currentWorkspace(ref);
  }
}

String _$currentWorkspaceHash() => r'a7b9be5faada8f84288ac243f197ad5ce1d6d426';

/// #1449 — starting a workspace: what a creation needs before it is one,
/// and the request id that makes a retry the SAME creation.
/// #2562 C2c -- on the chosen host's pinned client, read per call.

@ProviderFor(workspaceStart)
final workspaceStartProvider = WorkspaceStartProvider._();

/// #1449 — starting a workspace: what a creation needs before it is one,
/// and the request id that makes a retry the SAME creation.
/// #2562 C2c -- on the chosen host's pinned client, read per call.

final class WorkspaceStartProvider
    extends $FunctionalProvider<WorkspaceStart, WorkspaceStart, WorkspaceStart>
    with $Provider<WorkspaceStart> {
  /// #1449 — starting a workspace: what a creation needs before it is one,
  /// and the request id that makes a retry the SAME creation.
  /// #2562 C2c -- on the chosen host's pinned client, read per call.
  WorkspaceStartProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceStartProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceStartHash();

  @$internal
  @override
  $ProviderElement<WorkspaceStart> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WorkspaceStart create(Ref ref) {
    return workspaceStart(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkspaceStart value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkspaceStart>(value),
    );
  }
}

String _$workspaceStartHash() => r'9886d7e4a95779dd2932b8b756241a7dc93f65d9';

/// All memberships of the active workspace (owner management + event
/// decider computation, #107). A record joined into another is not among
/// them; a document of before finds it with `withJoined`. Who is only a
/// customer is not among them either; `withCustomers` looks one up.
// Shared by the persistent invoicing overview; workspace changes invalidate it.

@ProviderFor(workspaceMembers)
final workspaceMembersProvider = WorkspaceMembersProvider._();

/// All memberships of the active workspace (owner management + event
/// decider computation, #107). A record joined into another is not among
/// them; a document of before finds it with `withJoined`. Who is only a
/// customer is not among them either; `withCustomers` looks one up.
// Shared by the persistent invoicing overview; workspace changes invalidate it.

final class WorkspaceMembersProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Member>>,
          List<Member>,
          FutureOr<List<Member>>
        >
    with $FutureModifier<List<Member>>, $FutureProvider<List<Member>> {
  /// All memberships of the active workspace (owner management + event
  /// decider computation, #107). A record joined into another is not among
  /// them; a document of before finds it with `withJoined`. Who is only a
  /// customer is not among them either; `withCustomers` looks one up.
  // Shared by the persistent invoicing overview; workspace changes invalidate it.
  WorkspaceMembersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceMembersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceMembersHash();

  @$internal
  @override
  $FutureProviderElement<List<Member>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Member>> create(Ref ref) {
    return workspaceMembers(ref);
  }
}

String _$workspaceMembersHash() => r'eea3a56011c3d30606a3130634606f0b02fc8301';

/// All my membership rows across workspaces — one per profile (#89).

@ProviderFor(myMemberships)
final myMembershipsProvider = MyMembershipsProvider._();

/// All my membership rows across workspaces — one per profile (#89).

final class MyMembershipsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Member>>,
          List<Member>,
          FutureOr<List<Member>>
        >
    with $FutureModifier<List<Member>>, $FutureProvider<List<Member>> {
  /// All my membership rows across workspaces — one per profile (#89).
  MyMembershipsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myMembershipsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myMembershipsHash();

  @$internal
  @override
  $FutureProviderElement<List<Member>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Member>> create(Ref ref) {
    return myMemberships(ref);
  }
}

String _$myMembershipsHash() => r'3da2cb6b555413e150a4ba45fe3972cd7c17d59b';

/// Features enabled for the active workspace (#146). Deriving from
/// [currentWorkspace] is what makes flags "apply on connect": switching
/// profiles (#89) or refetching workspaces recomputes the set with the
/// new workspace's flags — no extra plumbing. No workspace = defaults.

@ProviderFor(enabledFeatures)
final enabledFeaturesProvider = EnabledFeaturesProvider._();

/// Features enabled for the active workspace (#146). Deriving from
/// [currentWorkspace] is what makes flags "apply on connect": switching
/// profiles (#89) or refetching workspaces recomputes the set with the
/// new workspace's flags — no extra plumbing. No workspace = defaults.

final class EnabledFeaturesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Set<WorkspaceFeature>>,
          Set<WorkspaceFeature>,
          FutureOr<Set<WorkspaceFeature>>
        >
    with
        $FutureModifier<Set<WorkspaceFeature>>,
        $FutureProvider<Set<WorkspaceFeature>> {
  /// Features enabled for the active workspace (#146). Deriving from
  /// [currentWorkspace] is what makes flags "apply on connect": switching
  /// profiles (#89) or refetching workspaces recomputes the set with the
  /// new workspace's flags — no extra plumbing. No workspace = defaults.
  EnabledFeaturesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'enabledFeaturesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$enabledFeaturesHash();

  @$internal
  @override
  $FutureProviderElement<Set<WorkspaceFeature>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Set<WorkspaceFeature>> create(Ref ref) {
    return enabledFeatures(ref);
  }
}

String _$enabledFeaturesHash() => r'e6bd60b4bdd880635871555eeee167b9ab5012fd';

/// Sync convenience over [enabledFeatures] for build methods and router
/// redirects. While the workspace is still loading it falls back to ALL
/// registry defaults (everything ON) so the shell never flashes a
/// reduced tab bar.

@ProviderFor(enabledFeaturesSync)
final enabledFeaturesSyncProvider = EnabledFeaturesSyncProvider._();

/// Sync convenience over [enabledFeatures] for build methods and router
/// redirects. While the workspace is still loading it falls back to ALL
/// registry defaults (everything ON) so the shell never flashes a
/// reduced tab bar.

final class EnabledFeaturesSyncProvider
    extends
        $FunctionalProvider<
          Set<WorkspaceFeature>,
          Set<WorkspaceFeature>,
          Set<WorkspaceFeature>
        >
    with $Provider<Set<WorkspaceFeature>> {
  /// Sync convenience over [enabledFeatures] for build methods and router
  /// redirects. While the workspace is still loading it falls back to ALL
  /// registry defaults (everything ON) so the shell never flashes a
  /// reduced tab bar.
  EnabledFeaturesSyncProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'enabledFeaturesSyncProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$enabledFeaturesSyncHash();

  @$internal
  @override
  $ProviderElement<Set<WorkspaceFeature>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Set<WorkspaceFeature> create(Ref ref) {
    return enabledFeaturesSync(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<WorkspaceFeature> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<WorkspaceFeature>>(value),
    );
  }
}

String _$enabledFeaturesSyncHash() =>
    r'3ef9eccff6ff1046ac01a3b95a6c2e722d2b1839';

/// #513 — MY effective permissions under the workspace's role matrix.
/// The one client-side gate: screens ask for a permission, never for a
/// role flag. Falls back to {} while member/workspace load.

@ProviderFor(myPermissions)
final myPermissionsProvider = MyPermissionsProvider._();

/// #513 — MY effective permissions under the workspace's role matrix.
/// The one client-side gate: screens ask for a permission, never for a
/// role flag. Falls back to {} while member/workspace load.

final class MyPermissionsProvider
    extends
        $FunctionalProvider<
          Set<WorkspacePermission>,
          Set<WorkspacePermission>,
          Set<WorkspacePermission>
        >
    with $Provider<Set<WorkspacePermission>> {
  /// #513 — MY effective permissions under the workspace's role matrix.
  /// The one client-side gate: screens ask for a permission, never for a
  /// role flag. Falls back to {} while member/workspace load.
  MyPermissionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myPermissionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myPermissionsHash();

  @$internal
  @override
  $ProviderElement<Set<WorkspacePermission>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Set<WorkspacePermission> create(Ref ref) {
    return myPermissions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<WorkspacePermission> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<WorkspacePermission>>(value),
    );
  }
}

String _$myPermissionsHash() => r'b512a9ff3997c0b3dcd47e8ca4ca4911dce49af8';

/// #2137 — I act on reservations as staff (book for others, check them
/// in, overrule, a whole level without the grant, their allowances): an
/// active admin or owner, or manageReservations through a role (0364).

@ProviderFor(actsForReservations)
final actsForReservationsProvider = ActsForReservationsProvider._();

/// #2137 — I act on reservations as staff (book for others, check them
/// in, overrule, a whole level without the grant, their allowances): an
/// active admin or owner, or manageReservations through a role (0364).

final class ActsForReservationsProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// #2137 — I act on reservations as staff (book for others, check them
  /// in, overrule, a whole level without the grant, their allowances): an
  /// active admin or owner, or manageReservations through a role (0364).
  ActsForReservationsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'actsForReservationsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$actsForReservationsHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return actsForReservations(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$actsForReservationsHash() =>
    r'c4bd6bb2fa3a107516087674ea2b279158567715';

/// Workspace-wide developer mode (#419, 0081): admin/owner-set, applies
/// to EVERY member — gates the e-invoice test environments and the
/// Developer screen. Realtime (0080) pushes a flip to all devices live.

@ProviderFor(devMode)
final devModeProvider = DevModeProvider._();

/// Workspace-wide developer mode (#419, 0081): admin/owner-set, applies
/// to EVERY member — gates the e-invoice test environments and the
/// Developer screen. Realtime (0080) pushes a flip to all devices live.

final class DevModeProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Workspace-wide developer mode (#419, 0081): admin/owner-set, applies
  /// to EVERY member — gates the e-invoice test environments and the
  /// Developer screen. Realtime (0080) pushes a flip to all devices live.
  DevModeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'devModeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$devModeHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return devMode(ref);
  }
}

String _$devModeHash() => r'd9285f032a1c2885a807711d30c11008c550b02b';

/// member id → email of the active workspace's members (#410). ADMIN
/// surface: short-circuits to {} for viewers who cannot administer (no
/// wasted RPC) — and the server enforces the same gate regardless.

@ProviderFor(memberEmails)
final memberEmailsProvider = MemberEmailsProvider._();

/// member id → email of the active workspace's members (#410). ADMIN
/// surface: short-circuits to {} for viewers who cannot administer (no
/// wasted RPC) — and the server enforces the same gate regardless.

final class MemberEmailsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// member id → email of the active workspace's members (#410). ADMIN
  /// surface: short-circuits to {} for viewers who cannot administer (no
  /// wasted RPC) — and the server enforces the same gate regardless.
  MemberEmailsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'memberEmailsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$memberEmailsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return memberEmails(ref);
  }
}

String _$memberEmailsHash() => r'b955b7b035d930f664290c67bea332404bce3c51';

/// The signed-in user's membership (roles!) in the active workspace.

@ProviderFor(myMember)
final myMemberProvider = MyMemberProvider._();

/// The signed-in user's membership (roles!) in the active workspace.

final class MyMemberProvider
    extends $FunctionalProvider<AsyncValue<Member?>, Member?, FutureOr<Member?>>
    with $FutureModifier<Member?>, $FutureProvider<Member?> {
  /// The signed-in user's membership (roles!) in the active workspace.
  MyMemberProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myMemberProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myMemberHash();

  @$internal
  @override
  $FutureProviderElement<Member?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Member?> create(Ref ref) {
    return myMember(ref);
  }
}

String _$myMemberHash() => r'db13cab6ba399867398ffe9ef97cb7accd824ff0';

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

@ProviderFor(managedIdentity)
final managedIdentityProvider = ManagedIdentityFamily._();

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

final class ManagedIdentityProvider
    extends
        $FunctionalProvider<
          AsyncValue<ManagedIdentityRead>,
          ManagedIdentityRead,
          FutureOr<ManagedIdentityRead>
        >
    with
        $FutureModifier<ManagedIdentityRead>,
        $FutureProvider<ManagedIdentityRead> {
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
  ManagedIdentityProvider._({
    required ManagedIdentityFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'managedIdentityProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$managedIdentityHash();

  @override
  String toString() {
    return r'managedIdentityProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ManagedIdentityRead> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ManagedIdentityRead> create(Ref ref) {
    final argument = this.argument as String;
    return managedIdentity(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ManagedIdentityProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$managedIdentityHash() => r'a5c00d0aca2d3fa4c3d5961eb7b155fc51c7414e';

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

final class ManagedIdentityFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ManagedIdentityRead>, String> {
  ManagedIdentityFamily._()
    : super(
        retry: null,
        name: r'managedIdentityProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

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

  ManagedIdentityProvider call(String memberId) =>
      ManagedIdentityProvider._(argument: memberId, from: this);

  @override
  String toString() => r'managedIdentityProvider';
}

/// #937 — whether the signed-in user operates the deployment.

@ProviderFor(isPlatformOwner)
final isPlatformOwnerProvider = IsPlatformOwnerProvider._();

/// #937 — whether the signed-in user operates the deployment.

final class IsPlatformOwnerProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// #937 — whether the signed-in user operates the deployment.
  IsPlatformOwnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isPlatformOwnerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$isPlatformOwnerHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return isPlatformOwner(ref);
  }
}

String _$isPlatformOwnerHash() => r'e415c736ab5d194613f7bb7546b038013807359e';

/// #937 — every workspace in the database; empty for anyone who is not
/// the platform owner (the RPC would refuse, so it is not even asked).

@ProviderFor(allWorkspaces)
final allWorkspacesProvider = AllWorkspacesProvider._();

/// #937 — every workspace in the database; empty for anyone who is not
/// the platform owner (the RPC would refuse, so it is not even asked).

final class AllWorkspacesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceOverview>>,
          List<WorkspaceOverview>,
          FutureOr<List<WorkspaceOverview>>
        >
    with
        $FutureModifier<List<WorkspaceOverview>>,
        $FutureProvider<List<WorkspaceOverview>> {
  /// #937 — every workspace in the database; empty for anyone who is not
  /// the platform owner (the RPC would refuse, so it is not even asked).
  AllWorkspacesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'allWorkspacesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$allWorkspacesHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceOverview>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceOverview>> create(Ref ref) {
    return allWorkspaces(ref);
  }
}

String _$allWorkspacesHash() => r'80c6b49cec0683a45ab62de61a879c639b7a4047';
