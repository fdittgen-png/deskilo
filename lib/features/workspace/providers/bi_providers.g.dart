// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bi_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(biModuleResult)
final biModuleResultProvider = BiModuleResultFamily._();

final class BiModuleResultProvider
    extends
        $FunctionalProvider<AsyncValue<BiResult>, BiResult, FutureOr<BiResult>>
    with $FutureModifier<BiResult>, $FutureProvider<BiResult> {
  BiModuleResultProvider._({
    required BiModuleResultFamily super.from,
    required (String, String, BiQueryContext) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biModuleResultProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biModuleResultHash();

  @override
  String toString() {
    return r'biModuleResultProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<BiResult> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<BiResult> create(Ref ref) {
    final argument = this.argument as (String, String, BiQueryContext);
    return biModuleResult(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is BiModuleResultProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biModuleResultHash() => r'7b8a71cde35a704ba912f65d735600ce3319dcc3';

final class BiModuleResultFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<BiResult>,
          (String, String, BiQueryContext)
        > {
  BiModuleResultFamily._()
    : super(
        retry: biRetry,
        name: r'biModuleResultProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  BiModuleResultProvider call(
    String workspaceId,
    String moduleId,
    BiQueryContext context,
  ) => BiModuleResultProvider._(
    argument: (workspaceId, moduleId, context),
    from: this,
  );

  @override
  String toString() => r'biModuleResultProvider';
}

/// The module's own figure for each of the [count] periods ending at
/// [end], oldest first, in one read however many periods there are. A period
/// the data does not know (before the history, one the server could not
/// answer or did not reach in time) is a gap in the series, never a zero, and
/// never fails the others. [filter] narrows a figure of the classes, as its own
/// card is narrowed. Asked again by a person, it asks the server again, once for
/// the cards that share the read.

@ProviderFor(biModuleSeries)
final biModuleSeriesProvider = BiModuleSeriesFamily._();

/// The module's own figure for each of the [count] periods ending at
/// [end], oldest first, in one read however many periods there are. A period
/// the data does not know (before the history, one the server could not
/// answer or did not reach in time) is a gap in the series, never a zero, and
/// never fails the others. [filter] narrows a figure of the classes, as its own
/// card is narrowed. Asked again by a person, it asks the server again, once for
/// the cards that share the read.

final class BiModuleSeriesProvider
    extends
        $FunctionalProvider<AsyncValue<BiSeries>, BiSeries, FutureOr<BiSeries>>
    with $FutureModifier<BiSeries>, $FutureProvider<BiSeries> {
  /// The module's own figure for each of the [count] periods ending at
  /// [end], oldest first, in one read however many periods there are. A period
  /// the data does not know (before the history, one the server could not
  /// answer or did not reach in time) is a gap in the series, never a zero, and
  /// never fails the others. [filter] narrows a figure of the classes, as its own
  /// card is narrowed. Asked again by a person, it asks the server again, once for
  /// the cards that share the read.
  BiModuleSeriesProvider._({
    required BiModuleSeriesFamily super.from,
    required (String, String, BiPeriod, int, BiFigureFilter?) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biModuleSeriesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biModuleSeriesHash();

  @override
  String toString() {
    return r'biModuleSeriesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<BiSeries> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<BiSeries> create(Ref ref) {
    final argument =
        this.argument as (String, String, BiPeriod, int, BiFigureFilter?);
    return biModuleSeries(
      ref,
      argument.$1,
      argument.$2,
      argument.$3,
      argument.$4,
      argument.$5,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BiModuleSeriesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biModuleSeriesHash() => r'6ccc4a678f7484eff506e3a17363325fb4cb89ff';

/// The module's own figure for each of the [count] periods ending at
/// [end], oldest first, in one read however many periods there are. A period
/// the data does not know (before the history, one the server could not
/// answer or did not reach in time) is a gap in the series, never a zero, and
/// never fails the others. [filter] narrows a figure of the classes, as its own
/// card is narrowed. Asked again by a person, it asks the server again, once for
/// the cards that share the read.

final class BiModuleSeriesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<BiSeries>,
          (String, String, BiPeriod, int, BiFigureFilter?)
        > {
  BiModuleSeriesFamily._()
    : super(
        retry: biRetry,
        name: r'biModuleSeriesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The module's own figure for each of the [count] periods ending at
  /// [end], oldest first, in one read however many periods there are. A period
  /// the data does not know (before the history, one the server could not
  /// answer or did not reach in time) is a gap in the series, never a zero, and
  /// never fails the others. [filter] narrows a figure of the classes, as its own
  /// card is narrowed. Asked again by a person, it asks the server again, once for
  /// the cards that share the read.

  BiModuleSeriesProvider call(
    String workspaceId,
    String moduleId,
    BiPeriod end,
    int count, [
    BiFigureFilter? filter,
  ]) => BiModuleSeriesProvider._(
    argument: (workspaceId, moduleId, end, count, filter),
    from: this,
  );

  @override
  String toString() => r'biModuleSeriesProvider';
}

/// The whole answers of [figure]'s function for the [count] periods ending at
/// [end], oldest first: one read, shared by every module drawn from them.

@ProviderFor(biWindowedSeries)
final biWindowedSeriesProvider = BiWindowedSeriesFamily._();

/// The whole answers of [figure]'s function for the [count] periods ending at
/// [end], oldest first: one read, shared by every module drawn from them.

final class BiWindowedSeriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<BiBatchEntry>>,
          List<BiBatchEntry>,
          FutureOr<List<BiBatchEntry>>
        >
    with
        $FutureModifier<List<BiBatchEntry>>,
        $FutureProvider<List<BiBatchEntry>> {
  /// The whole answers of [figure]'s function for the [count] periods ending at
  /// [end], oldest first: one read, shared by every module drawn from them.
  BiWindowedSeriesProvider._({
    required BiWindowedSeriesFamily super.from,
    required (String, BiWindowedFigure, BiPeriod, int) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biWindowedSeriesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biWindowedSeriesHash();

  @override
  String toString() {
    return r'biWindowedSeriesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<BiBatchEntry>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<BiBatchEntry>> create(Ref ref) {
    final argument = this.argument as (String, BiWindowedFigure, BiPeriod, int);
    return biWindowedSeries(
      ref,
      argument.$1,
      argument.$2,
      argument.$3,
      argument.$4,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BiWindowedSeriesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biWindowedSeriesHash() => r'73048b4aa0d24b4cb384af6bf246f11bfa6d14be';

/// The whole answers of [figure]'s function for the [count] periods ending at
/// [end], oldest first: one read, shared by every module drawn from them.

final class BiWindowedSeriesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<BiBatchEntry>>,
          (String, BiWindowedFigure, BiPeriod, int)
        > {
  BiWindowedSeriesFamily._()
    : super(
        retry: biRetry,
        name: r'biWindowedSeriesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The whole answers of [figure]'s function for the [count] periods ending at
  /// [end], oldest first: one read, shared by every module drawn from them.

  BiWindowedSeriesProvider call(
    String workspaceId,
    BiWindowedFigure figure,
    BiPeriod end,
    int count,
  ) => BiWindowedSeriesProvider._(
    argument: (workspaceId, figure, end, count),
    from: this,
  );

  @override
  String toString() => r'biWindowedSeriesProvider';
}

/// #1923 C — the saved views, through their definer RPCs.

@ProviderFor(biViewRepository)
final biViewRepositoryProvider = BiViewRepositoryProvider._();

/// #1923 C — the saved views, through their definer RPCs.

final class BiViewRepositoryProvider
    extends
        $FunctionalProvider<
          BiViewRepository,
          BiViewRepository,
          BiViewRepository
        >
    with $Provider<BiViewRepository> {
  /// #1923 C — the saved views, through their definer RPCs.
  BiViewRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'biViewRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$biViewRepositoryHash();

  @$internal
  @override
  $ProviderElement<BiViewRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BiViewRepository create(Ref ref) {
    return biViewRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BiViewRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BiViewRepository>(value),
    );
  }
}

String _$biViewRepositoryHash() => r'2864d593a22be3af134fe0fcff9aef64a87f6b37';

/// The reader's private views and the workspace's team views.
/// The saved views as the server shows them to this reader now: read again
/// when a right changes, so a figure withheld since is withheld here too.

@ProviderFor(biViews)
final biViewsProvider = BiViewsFamily._();

/// The reader's private views and the workspace's team views.
/// The saved views as the server shows them to this reader now: read again
/// when a right changes, so a figure withheld since is withheld here too.

final class BiViewsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<BiSavedView>>,
          List<BiSavedView>,
          FutureOr<List<BiSavedView>>
        >
    with
        $FutureModifier<List<BiSavedView>>,
        $FutureProvider<List<BiSavedView>> {
  /// The reader's private views and the workspace's team views.
  /// The saved views as the server shows them to this reader now: read again
  /// when a right changes, so a figure withheld since is withheld here too.
  BiViewsProvider._({
    required BiViewsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'biViewsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biViewsHash();

  @override
  String toString() {
    return r'biViewsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<BiSavedView>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<BiSavedView>> create(Ref ref) {
    final argument = this.argument as String;
    return biViews(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is BiViewsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biViewsHash() => r'24ab90166a73de09ae30ad4bda149c3e42128851';

/// The reader's private views and the workspace's team views.
/// The saved views as the server shows them to this reader now: read again
/// when a right changes, so a figure withheld since is withheld here too.

final class BiViewsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<BiSavedView>>, String> {
  BiViewsFamily._()
    : super(
        retry: null,
        name: r'biViewsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The reader's private views and the workspace's team views.
  /// The saved views as the server shows them to this reader now: read again
  /// when a right changes, so a figure withheld since is withheld here too.

  BiViewsProvider call(String workspaceId) =>
      BiViewsProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'biViewsProvider';
}

@ProviderFor(biViewActions)
final biViewActionsProvider = BiViewActionsProvider._();

final class BiViewActionsProvider
    extends $FunctionalProvider<BiViewActions, BiViewActions, BiViewActions>
    with $Provider<BiViewActions> {
  BiViewActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'biViewActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$biViewActionsHash();

  @$internal
  @override
  $ProviderElement<BiViewActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BiViewActions create(Ref ref) {
    return biViewActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BiViewActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BiViewActions>(value),
    );
  }
}

String _$biViewActionsHash() => r'0e4e30edaf09fa66627b7a9fe222efa294b713eb';
