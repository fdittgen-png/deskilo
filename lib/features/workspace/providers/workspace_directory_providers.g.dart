// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_directory_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// ISO weekdays (1=Mon..7=Sun) the active workspace is open on (#127).
/// The document library (#500) — RLS trims rows to the caller's role.

@ProviderFor(workspaceDocuments)
final workspaceDocumentsProvider = WorkspaceDocumentsProvider._();

/// ISO weekdays (1=Mon..7=Sun) the active workspace is open on (#127).
/// The document library (#500) — RLS trims rows to the caller's role.

final class WorkspaceDocumentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceDocument>>,
          List<WorkspaceDocument>,
          FutureOr<List<WorkspaceDocument>>
        >
    with
        $FutureModifier<List<WorkspaceDocument>>,
        $FutureProvider<List<WorkspaceDocument>> {
  /// ISO weekdays (1=Mon..7=Sun) the active workspace is open on (#127).
  /// The document library (#500) — RLS trims rows to the caller's role.
  WorkspaceDocumentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceDocumentsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceDocumentsHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceDocument>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceDocument>> create(Ref ref) {
    return workspaceDocuments(ref);
  }
}

String _$workspaceDocumentsHash() =>
    r'bdab372d7600470af319834cb90cb4d237bf51bb';

/// #945 — the workspace's sites, default first.

@ProviderFor(sites)
final sitesProvider = SitesProvider._();

/// #945 — the workspace's sites, default first.

final class SitesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Site>>,
          List<Site>,
          FutureOr<List<Site>>
        >
    with $FutureModifier<List<Site>>, $FutureProvider<List<Site>> {
  /// #945 — the workspace's sites, default first.
  SitesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sitesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sitesHash();

  @$internal
  @override
  $FutureProviderElement<List<Site>> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<List<Site>> create(Ref ref) {
    return sites(ref);
  }
}

String _$sitesHash() => r'9ec2f563e2d13a4c811088f8286ba63cb41148a5';

/// #974 — the sites of one workspace the person belongs to, for the
/// profiles list (which spans every workspace, not only the active one).

@ProviderFor(sitesOf)
final sitesOfProvider = SitesOfFamily._();

/// #974 — the sites of one workspace the person belongs to, for the
/// profiles list (which spans every workspace, not only the active one).

final class SitesOfProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Site>>,
          List<Site>,
          FutureOr<List<Site>>
        >
    with $FutureModifier<List<Site>>, $FutureProvider<List<Site>> {
  /// #974 — the sites of one workspace the person belongs to, for the
  /// profiles list (which spans every workspace, not only the active one).
  SitesOfProvider._({
    required SitesOfFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'sitesOfProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sitesOfHash();

  @override
  String toString() {
    return r'sitesOfProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<Site>> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<List<Site>> create(Ref ref) {
    final argument = this.argument as String;
    return sitesOf(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SitesOfProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sitesOfHash() => r'0b8ce05ad10af9d1a709455e3a8e13e5fc258af6';

/// #974 — the sites of one workspace the person belongs to, for the
/// profiles list (which spans every workspace, not only the active one).

final class SitesOfFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<Site>>, String> {
  SitesOfFamily._()
    : super(
        retry: null,
        name: r'sitesOfProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #974 — the sites of one workspace the person belongs to, for the
  /// profiles list (which spans every workspace, not only the active one).

  SitesOfProvider call(String workspaceId) =>
      SitesOfProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'sitesOfProvider';
}

/// #1120 — every template the member may read. Invalidated by the
/// library screen after a save, a share or a delete.

@ProviderFor(workspaceTemplates)
final workspaceTemplatesProvider = WorkspaceTemplatesProvider._();

/// #1120 — every template the member may read. Invalidated by the
/// library screen after a save, a share or a delete.

final class WorkspaceTemplatesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceTemplate>>,
          List<WorkspaceTemplate>,
          FutureOr<List<WorkspaceTemplate>>
        >
    with
        $FutureModifier<List<WorkspaceTemplate>>,
        $FutureProvider<List<WorkspaceTemplate>> {
  /// #1120 — every template the member may read. Invalidated by the
  /// library screen after a save, a share or a delete.
  WorkspaceTemplatesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceTemplatesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceTemplatesHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceTemplate>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceTemplate>> create(Ref ref) {
    return workspaceTemplates(ref);
  }
}

String _$workspaceTemplatesHash() =>
    r'a11de99e16f7949050568c1162d1f463a0e42836';

/// My development spaces: test data that Me shows apart and never counts.

@ProviderFor(myDevelopmentWorkspaceIds)
final myDevelopmentWorkspaceIdsProvider = MyDevelopmentWorkspaceIdsProvider._();

/// My development spaces: test data that Me shows apart and never counts.

final class MyDevelopmentWorkspaceIdsProvider
    extends $FunctionalProvider<Set<String>, Set<String>, Set<String>>
    with $Provider<Set<String>> {
  /// My development spaces: test data that Me shows apart and never counts.
  MyDevelopmentWorkspaceIdsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myDevelopmentWorkspaceIdsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myDevelopmentWorkspaceIdsHash();

  @$internal
  @override
  $ProviderElement<Set<String>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Set<String> create(Ref ref) {
    return myDevelopmentWorkspaceIds(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String>>(value),
    );
  }
}

String _$myDevelopmentWorkspaceIdsHash() =>
    r'dda3821c5ee11c12ffffe66058337dd306bd8e61';

/// #2216 — whether a mention picked in a message names the person for the
/// server (`[at:id|name]`, notified) or stays the plain `@name`.

@ProviderFor(messageMentionsOn)
final messageMentionsOnProvider = MessageMentionsOnProvider._();

/// #2216 — whether a mention picked in a message names the person for the
/// server (`[at:id|name]`, notified) or stays the plain `@name`.

final class MessageMentionsOnProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// #2216 — whether a mention picked in a message names the person for the
  /// server (`[at:id|name]`, notified) or stays the plain `@name`.
  MessageMentionsOnProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'messageMentionsOnProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$messageMentionsOnHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return messageMentionsOn(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$messageMentionsOnHash() => r'd3d14c2d9cba7f5f7000f837892b8428380209ed';
