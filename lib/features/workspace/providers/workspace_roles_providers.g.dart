// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_roles_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #1528 — the roles a workspace defined itself.

@ProviderFor(workspaceRolesRepository)
final workspaceRolesRepositoryProvider = WorkspaceRolesRepositoryProvider._();

/// #1528 — the roles a workspace defined itself.

final class WorkspaceRolesRepositoryProvider
    extends
        $FunctionalProvider<
          WorkspaceRolesRepository,
          WorkspaceRolesRepository,
          WorkspaceRolesRepository
        >
    with $Provider<WorkspaceRolesRepository> {
  /// #1528 — the roles a workspace defined itself.
  WorkspaceRolesRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceRolesRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceRolesRepositoryHash();

  @$internal
  @override
  $ProviderElement<WorkspaceRolesRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  WorkspaceRolesRepository create(Ref ref) {
    return workspaceRolesRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkspaceRolesRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkspaceRolesRepository>(value),
    );
  }
}

String _$workspaceRolesRepositoryHash() =>
    r'756b11cffbf9be6756ec4752ce861004607b06d8';

/// The active workspace's own roles, or none while the feature is off.
///
/// The flag is read here rather than on each surface, so a space that
/// never turned it on makes no request at all.
// #2085 — kept alive: myPermissions (kept alive) reads it.

@ProviderFor(workspaceRoles)
final workspaceRolesProvider = WorkspaceRolesProvider._();

/// The active workspace's own roles, or none while the feature is off.
///
/// The flag is read here rather than on each surface, so a space that
/// never turned it on makes no request at all.
// #2085 — kept alive: myPermissions (kept alive) reads it.

final class WorkspaceRolesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceRole>>,
          List<WorkspaceRole>,
          FutureOr<List<WorkspaceRole>>
        >
    with
        $FutureModifier<List<WorkspaceRole>>,
        $FutureProvider<List<WorkspaceRole>> {
  /// The active workspace's own roles, or none while the feature is off.
  ///
  /// The flag is read here rather than on each surface, so a space that
  /// never turned it on makes no request at all.
  // #2085 — kept alive: myPermissions (kept alive) reads it.
  WorkspaceRolesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceRolesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceRolesHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceRole>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceRole>> create(Ref ref) {
    return workspaceRoles(ref);
  }
}

String _$workspaceRolesHash() => r'e3080a551c796de0ef11a8a36fcfba35bced40ea';

/// The rights the signed-in person may give a role; none for whoever does not manage the roles, who asks the server nothing.

@ProviderFor(rightsIMayGive)
final rightsIMayGiveProvider = RightsIMayGiveProvider._();

/// The rights the signed-in person may give a role; none for whoever does not manage the roles, who asks the server nothing.

final class RightsIMayGiveProvider
    extends
        $FunctionalProvider<
          AsyncValue<Set<WorkspacePermission>>,
          Set<WorkspacePermission>,
          FutureOr<Set<WorkspacePermission>>
        >
    with
        $FutureModifier<Set<WorkspacePermission>>,
        $FutureProvider<Set<WorkspacePermission>> {
  /// The rights the signed-in person may give a role; none for whoever does not manage the roles, who asks the server nothing.
  RightsIMayGiveProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'rightsIMayGiveProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$rightsIMayGiveHash();

  @$internal
  @override
  $FutureProviderElement<Set<WorkspacePermission>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Set<WorkspacePermission>> create(Ref ref) {
    return rightsIMayGive(ref);
  }
}

String _$rightsIMayGiveHash() => r'467f40bf665c18ea4bbd8a6e9da37ce47682ad13';

/// Who holds one role.

@ProviderFor(roleMembers)
final roleMembersProvider = RoleMembersFamily._();

/// Who holds one role.

final class RoleMembersProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String>>,
          List<String>,
          FutureOr<List<String>>
        >
    with $FutureModifier<List<String>>, $FutureProvider<List<String>> {
  /// Who holds one role.
  RoleMembersProvider._({
    required RoleMembersFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'roleMembersProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$roleMembersHash();

  @override
  String toString() {
    return r'roleMembersProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<String>> create(Ref ref) {
    final argument = this.argument as String;
    return roleMembers(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is RoleMembersProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$roleMembersHash() => r'e18b1db28cbb553ad462446c51503d744a83faeb';

/// Who holds one role.

final class RoleMembersFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<String>>, String> {
  RoleMembersFamily._()
    : super(
        retry: null,
        name: r'roleMembersProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Who holds one role.

  RoleMembersProvider call(String roleId) =>
      RoleMembersProvider._(argument: roleId, from: this);

  @override
  String toString() => r'roleMembersProvider';
}

/// #2085 — who holds which of the workspace's own roles: member id → the
/// ids of the roles they hold. Empty while the feature is off, like the
/// roles themselves.
// #2085 — kept alive: myPermissions (kept alive) reads it.

@ProviderFor(workspaceRoleAssignments)
final workspaceRoleAssignmentsProvider = WorkspaceRoleAssignmentsProvider._();

/// #2085 — who holds which of the workspace's own roles: member id → the
/// ids of the roles they hold. Empty while the feature is off, like the
/// roles themselves.
// #2085 — kept alive: myPermissions (kept alive) reads it.

final class WorkspaceRoleAssignmentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, Set<String>>>,
          Map<String, Set<String>>,
          FutureOr<Map<String, Set<String>>>
        >
    with
        $FutureModifier<Map<String, Set<String>>>,
        $FutureProvider<Map<String, Set<String>>> {
  /// #2085 — who holds which of the workspace's own roles: member id → the
  /// ids of the roles they hold. Empty while the feature is off, like the
  /// roles themselves.
  // #2085 — kept alive: myPermissions (kept alive) reads it.
  WorkspaceRoleAssignmentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceRoleAssignmentsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceRoleAssignmentsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, Set<String>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, Set<String>>> create(Ref ref) {
    return workspaceRoleAssignments(ref);
  }
}

String _$workspaceRoleAssignmentsHash() =>
    r'2a3a04d0fa1fb3985706f7034974fc916a017d7e';

/// #2085 — what the roles I hold add to my permissions.
///
/// `has_permission` has counted them since 0247; the app did not, so a
/// treasurer was granted the finances by the server and never shown the
/// way there. `effectivePermissions` still drops them while `customRoles`
/// is off, exactly as the server does.
// #2085 — kept alive: myPermissions (kept alive) reads it.

@ProviderFor(myRolePermissions)
final myRolePermissionsProvider = MyRolePermissionsProvider._();

/// #2085 — what the roles I hold add to my permissions.
///
/// `has_permission` has counted them since 0247; the app did not, so a
/// treasurer was granted the finances by the server and never shown the
/// way there. `effectivePermissions` still drops them while `customRoles`
/// is off, exactly as the server does.
// #2085 — kept alive: myPermissions (kept alive) reads it.

final class MyRolePermissionsProvider
    extends
        $FunctionalProvider<
          Set<WorkspacePermission>,
          Set<WorkspacePermission>,
          Set<WorkspacePermission>
        >
    with $Provider<Set<WorkspacePermission>> {
  /// #2085 — what the roles I hold add to my permissions.
  ///
  /// `has_permission` has counted them since 0247; the app did not, so a
  /// treasurer was granted the finances by the server and never shown the
  /// way there. `effectivePermissions` still drops them while `customRoles`
  /// is off, exactly as the server does.
  // #2085 — kept alive: myPermissions (kept alive) reads it.
  MyRolePermissionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myRolePermissionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myRolePermissionsHash();

  @$internal
  @override
  $ProviderElement<Set<WorkspacePermission>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Set<WorkspacePermission> create(Ref ref) {
    return myRolePermissions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<WorkspacePermission> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<WorkspacePermission>>(value),
    );
  }
}

String _$myRolePermissionsHash() => r'b0b63a31a57b3fa378e80cc42c4d8ca7c3480c38';
