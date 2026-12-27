// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'floor_plan_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #2564 O1 -- the client the plan feature's repositories run on: the
/// verified host of the selected workspace (never the root for a connected
/// one).

@ProviderFor(planClient)
final planClientProvider = PlanClientProvider._();

/// #2564 O1 -- the client the plan feature's repositories run on: the
/// verified host of the selected workspace (never the root for a connected
/// one).

final class PlanClientProvider
    extends $FunctionalProvider<SupabaseClient, SupabaseClient, SupabaseClient>
    with $Provider<SupabaseClient> {
  /// #2564 O1 -- the client the plan feature's repositories run on: the
  /// verified host of the selected workspace (never the root for a connected
  /// one).
  PlanClientProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'planClientProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$planClientHash();

  @$internal
  @override
  $ProviderElement<SupabaseClient> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SupabaseClient create(Ref ref) {
    return planClient(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SupabaseClient value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SupabaseClient>(value),
    );
  }
}

String _$planClientHash() => r'4cb43694f8830239c2ce2cd7aec8deed2fe4bf23';

@ProviderFor(floorPlanRepository)
final floorPlanRepositoryProvider = FloorPlanRepositoryProvider._();

final class FloorPlanRepositoryProvider
    extends
        $FunctionalProvider<
          FloorPlanRepository,
          FloorPlanRepository,
          FloorPlanRepository
        >
    with $Provider<FloorPlanRepository> {
  FloorPlanRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'floorPlanRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$floorPlanRepositoryHash();

  @$internal
  @override
  $ProviderElement<FloorPlanRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FloorPlanRepository create(Ref ref) {
    return floorPlanRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FloorPlanRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FloorPlanRepository>(value),
    );
  }
}

String _$floorPlanRepositoryHash() =>
    r'6a6a8f6b255c3cc408d5035eb6fa22848d02e520';

/// Levels of the active workspace, sorted by sort_order.

@ProviderFor(levels)
final levelsProvider = LevelsProvider._();

/// Levels of the active workspace, sorted by sort_order.

final class LevelsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Level>>,
          List<Level>,
          FutureOr<List<Level>>
        >
    with $FutureModifier<List<Level>>, $FutureProvider<List<Level>> {
  /// Levels of the active workspace, sorted by sort_order.
  LevelsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'levelsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$levelsHash();

  @$internal
  @override
  $FutureProviderElement<List<Level>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Level>> create(Ref ref) {
    return levels(ref);
  }
}

String _$levelsHash() => r'2375fc3fa295ae9cf60fdd671433cf374a9bac27';

/// The sites the floors of the current business had, with the days a move may count from.

@ProviderFor(floorSites)
final floorSitesProvider = FloorSitesProvider._();

/// The sites the floors of the current business had, with the days a move may count from.

final class FloorSitesProvider
    extends
        $FunctionalProvider<
          AsyncValue<FloorSites?>,
          FloorSites?,
          FutureOr<FloorSites?>
        >
    with $FutureModifier<FloorSites?>, $FutureProvider<FloorSites?> {
  /// The sites the floors of the current business had, with the days a move may count from.
  FloorSitesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'floorSitesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$floorSitesHash();

  @$internal
  @override
  $FutureProviderElement<FloorSites?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<FloorSites?> create(Ref ref) {
    return floorSites(ref);
  }
}

String _$floorSitesHash() => r'a7e81c8dbac9f158f43844186214f22576312637';

/// The moves of the floors between the sites.

@ProviderFor(floorSiteCommands)
final floorSiteCommandsProvider = FloorSiteCommandsProvider._();

/// The moves of the floors between the sites.

final class FloorSiteCommandsProvider
    extends
        $FunctionalProvider<
          FloorSiteCommands,
          FloorSiteCommands,
          FloorSiteCommands
        >
    with $Provider<FloorSiteCommands> {
  /// The moves of the floors between the sites.
  FloorSiteCommandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'floorSiteCommandsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$floorSiteCommandsHash();

  @$internal
  @override
  $ProviderElement<FloorSiteCommands> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FloorSiteCommands create(Ref ref) {
    return floorSiteCommands(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FloorSiteCommands value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FloorSiteCommands>(value),
    );
  }
}

String _$floorSiteCommandsHash() => r'a26da78725777042acc8f7aee99b0c97746f8d9b';

/// Everything drawn on one level. Family-keyed by level id.

@ProviderFor(floorPlan)
final floorPlanProvider = FloorPlanFamily._();

/// Everything drawn on one level. Family-keyed by level id.

final class FloorPlanProvider
    extends
        $FunctionalProvider<
          AsyncValue<FloorPlan>,
          FloorPlan,
          FutureOr<FloorPlan>
        >
    with $FutureModifier<FloorPlan>, $FutureProvider<FloorPlan> {
  /// Everything drawn on one level. Family-keyed by level id.
  FloorPlanProvider._({
    required FloorPlanFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'floorPlanProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$floorPlanHash();

  @override
  String toString() {
    return r'floorPlanProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<FloorPlan> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<FloorPlan> create(Ref ref) {
    final argument = this.argument as String;
    return floorPlan(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FloorPlanProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$floorPlanHash() => r'028b3e4468d2d5bb48348bbd181c683ee7e560ec';

/// Everything drawn on one level. Family-keyed by level id.

final class FloorPlanFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<FloorPlan>, String> {
  FloorPlanFamily._()
    : super(
        retry: null,
        name: r'floorPlanProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Everything drawn on one level. Family-keyed by level id.

  FloorPlanProvider call(String levelId) =>
      FloorPlanProvider._(argument: levelId, from: this);

  @override
  String toString() => r'floorPlanProvider';
}

@ProviderFor(levelBackground)
final levelBackgroundProvider = LevelBackgroundFamily._();

final class LevelBackgroundProvider
    extends
        $FunctionalProvider<
          AsyncValue<ui.Image?>,
          ui.Image?,
          FutureOr<ui.Image?>
        >
    with $FutureModifier<ui.Image?>, $FutureProvider<ui.Image?> {
  LevelBackgroundProvider._({
    required LevelBackgroundFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'levelBackgroundProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$levelBackgroundHash();

  @override
  String toString() {
    return r'levelBackgroundProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ui.Image?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<ui.Image?> create(Ref ref) {
    final argument = this.argument as String;
    return levelBackground(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is LevelBackgroundProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$levelBackgroundHash() => r'728d8cbd644316a50709709b9b2b6184610ab649';

final class LevelBackgroundFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ui.Image?>, String> {
  LevelBackgroundFamily._()
    : super(
        retry: null,
        name: r'levelBackgroundProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  LevelBackgroundProvider call(String levelId) =>
      LevelBackgroundProvider._(argument: levelId, from: this);

  @override
  String toString() => r'levelBackgroundProvider';
}

/// A single plan illustration image decoded (0037), keyed by image id.

@ProviderFor(planImage)
final planImageProvider = PlanImageFamily._();

/// A single plan illustration image decoded (0037), keyed by image id.

final class PlanImageProvider
    extends
        $FunctionalProvider<
          AsyncValue<ui.Image?>,
          ui.Image?,
          FutureOr<ui.Image?>
        >
    with $FutureModifier<ui.Image?>, $FutureProvider<ui.Image?> {
  /// A single plan illustration image decoded (0037), keyed by image id.
  PlanImageProvider._({
    required PlanImageFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'planImageProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$planImageHash();

  @override
  String toString() {
    return r'planImageProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ui.Image?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<ui.Image?> create(Ref ref) {
    final argument = this.argument as String;
    return planImage(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PlanImageProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$planImageHash() => r'051d84168459c621d1305c36d2f8764176c4ca37';

/// A single plan illustration image decoded (0037), keyed by image id.

final class PlanImageFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ui.Image?>, String> {
  PlanImageFamily._()
    : super(
        retry: null,
        name: r'planImageProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// A single plan illustration image decoded (0037), keyed by image id.

  PlanImageProvider call(String imageId) =>
      PlanImageProvider._(argument: imageId, from: this);

  @override
  String toString() => r'planImageProvider';
}

/// seat/office id → display name for the active workspace (labels in the
/// calendar and event feeds without loading every level's plan).

@ProviderFor(targetNames)
final targetNamesProvider = TargetNamesProvider._();

/// seat/office id → display name for the active workspace (labels in the
/// calendar and event feeds without loading every level's plan).

final class TargetNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// seat/office id → display name for the active workspace (labels in the
  /// calendar and event feeds without loading every level's plan).
  TargetNamesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'targetNamesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$targetNamesHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return targetNames(ref);
  }
}

String _$targetNamesHash() => r'd78778baa7ab93360a93b78b58714ecca3edb760';

/// seat/desk/office id → the id of its level, for the active workspace.

@ProviderFor(targetLevels)
final targetLevelsProvider = TargetLevelsProvider._();

/// seat/desk/office id → the id of its level, for the active workspace.

final class TargetLevelsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// seat/desk/office id → the id of its level, for the active workspace.
  TargetLevelsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'targetLevelsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$targetLevelsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return targetLevels(ref);
  }
}

String _$targetLevelsHash() => r'd242caf76cb7bc8b7239f4f866da4e8905ee0e34';
