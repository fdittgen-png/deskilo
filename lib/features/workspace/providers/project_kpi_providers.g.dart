// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'project_kpi_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the figures over the projects come from.

@ProviderFor(projectKpiRepository)
final projectKpiRepositoryProvider = ProjectKpiRepositoryProvider._();

/// Where the figures over the projects come from.

final class ProjectKpiRepositoryProvider
    extends
        $FunctionalProvider<
          ProjectKpiRepository,
          ProjectKpiRepository,
          ProjectKpiRepository
        >
    with $Provider<ProjectKpiRepository> {
  /// Where the figures over the projects come from.
  ProjectKpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'projectKpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$projectKpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<ProjectKpiRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ProjectKpiRepository create(Ref ref) {
    return projectKpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProjectKpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProjectKpiRepository>(value),
    );
  }
}

String _$projectKpiRepositoryHash() =>
    r'9a73e16e2bb2eb463f1134a2ed8c384c10f3c876';

/// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.

@ProviderFor(projectHoursFigure)
final projectHoursFigureProvider = ProjectHoursFigureFamily._();

/// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.

final class ProjectHoursFigureProvider
    extends
        $FunctionalProvider<
          AsyncValue<ProjectHoursKpi>,
          ProjectHoursKpi,
          FutureOr<ProjectHoursKpi>
        >
    with $FutureModifier<ProjectHoursKpi>, $FutureProvider<ProjectHoursKpi> {
  /// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.
  ProjectHoursFigureProvider._({
    required ProjectHoursFigureFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'projectHoursFigureProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$projectHoursFigureHash();

  @override
  String toString() {
    return r'projectHoursFigureProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<ProjectHoursKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ProjectHoursKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return projectHoursFigure(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is ProjectHoursFigureProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$projectHoursFigureHash() =>
    r'fd0a3b73cb713cab20170666505bed87dae2a266';

/// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.

final class ProjectHoursFigureFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<ProjectHoursKpi>,
          (String, String, String)
        > {
  ProjectHoursFigureFamily._()
    : super(
        retry: kpiRetry,
        name: r'projectHoursFigureProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The hours over the projects of [workspaceId] in whole months; read again when the reader's rights change.

  ProjectHoursFigureProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => ProjectHoursFigureProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'projectHoursFigureProvider';
}

/// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.

@ProviderFor(projectMarginFigure)
final projectMarginFigureProvider = ProjectMarginFigureFamily._();

/// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.

final class ProjectMarginFigureProvider
    extends
        $FunctionalProvider<
          AsyncValue<ProjectMarginKpi>,
          ProjectMarginKpi,
          FutureOr<ProjectMarginKpi>
        >
    with $FutureModifier<ProjectMarginKpi>, $FutureProvider<ProjectMarginKpi> {
  /// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.
  ProjectMarginFigureProvider._({
    required ProjectMarginFigureFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'projectMarginFigureProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$projectMarginFigureHash();

  @override
  String toString() {
    return r'projectMarginFigureProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<ProjectMarginKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ProjectMarginKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return projectMarginFigure(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is ProjectMarginFigureProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$projectMarginFigureHash() =>
    r'ffdfb24219cb9e610409e4f9e0b8c07ca1b10ab1';

/// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.

final class ProjectMarginFigureFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<ProjectMarginKpi>,
          (String, String, String)
        > {
  ProjectMarginFigureFamily._()
    : super(
        retry: kpiRetry,
        name: r'projectMarginFigureProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The margin over the projects of [workspaceId] in whole months; read again when the reader's rights change.

  ProjectMarginFigureProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => ProjectMarginFigureProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'projectMarginFigureProvider';
}
