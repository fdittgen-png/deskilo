// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'my_reservations_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The read, one host per call through that host's own verified client;
/// the limits from the personal home's platform settings. Demo overrides
/// it with the fixture's spaces.

@ProviderFor(myReservationsRepository)
final myReservationsRepositoryProvider = MyReservationsRepositoryProvider._();

/// The read, one host per call through that host's own verified client;
/// the limits from the personal home's platform settings. Demo overrides
/// it with the fixture's spaces.

final class MyReservationsRepositoryProvider
    extends
        $FunctionalProvider<
          MyReservationsRepository,
          MyReservationsRepository,
          MyReservationsRepository
        >
    with $Provider<MyReservationsRepository> {
  /// The read, one host per call through that host's own verified client;
  /// the limits from the personal home's platform settings. Demo overrides
  /// it with the fixture's spaces.
  MyReservationsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myReservationsRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationsRepositoryHash();

  @$internal
  @override
  $ProviderElement<MyReservationsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  MyReservationsRepository create(Ref ref) {
    return myReservationsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MyReservationsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MyReservationsRepository>(value),
    );
  }
}

String _$myReservationsRepositoryHash() =>
    r'19525fd17ea02cedaa87d23d8a5d1c6e1e5aa4c7';

/// #2553 C3 -- View, Cancel and Check in of a row, each through the host
/// the row was read from; View reads with the same strict adapter. Demo
/// overrides it with the fixture's spaces.

@ProviderFor(myReservationActions)
final myReservationActionsProvider = MyReservationActionsProvider._();

/// #2553 C3 -- View, Cancel and Check in of a row, each through the host
/// the row was read from; View reads with the same strict adapter. Demo
/// overrides it with the fixture's spaces.

final class MyReservationActionsProvider
    extends
        $FunctionalProvider<
          MyReservationActions,
          MyReservationActions,
          MyReservationActions
        >
    with $Provider<MyReservationActions> {
  /// #2553 C3 -- View, Cancel and Check in of a row, each through the host
  /// the row was read from; View reads with the same strict adapter. Demo
  /// overrides it with the fixture's spaces.
  MyReservationActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myReservationActionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationActionsHash();

  @$internal
  @override
  $ProviderElement<MyReservationActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  MyReservationActions create(Ref ref) {
    return myReservationActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MyReservationActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MyReservationActions>(value),
    );
  }
}

String _$myReservationActionsHash() =>
    r'20f124cbec7dcb644f289755ce794e8d3171121b';

/// The personal home's limits for these reads; a registry without the
/// rows fails typed.

@ProviderFor(myReservationsLimits)
final myReservationsLimitsProvider = MyReservationsLimitsProvider._();

/// The personal home's limits for these reads; a registry without the
/// rows fails typed.

final class MyReservationsLimitsProvider
    extends
        $FunctionalProvider<
          AsyncValue<MyReservationsLimits>,
          MyReservationsLimits,
          FutureOr<MyReservationsLimits>
        >
    with
        $FutureModifier<MyReservationsLimits>,
        $FutureProvider<MyReservationsLimits> {
  /// The personal home's limits for these reads; a registry without the
  /// rows fails typed.
  MyReservationsLimitsProvider._()
    : super(
        from: null,
        argument: null,
        retry: personalReadRetry,
        name: r'myReservationsLimitsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationsLimitsHash();

  @$internal
  @override
  $FutureProviderElement<MyReservationsLimits> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<MyReservationsLimits> create(Ref ref) {
    return myReservationsLimits(ref);
  }
}

String _$myReservationsLimitsHash() =>
    r'76610b2378eab3583c642f238f4bfff192909bab';

/// The window a person starts with and the longest one they may ask for.

@ProviderFor(MyReservationsWindowController)
final myReservationsWindowControllerProvider =
    MyReservationsWindowControllerProvider._();

/// The window a person starts with and the longest one they may ask for.
final class MyReservationsWindowControllerProvider
    extends
        $AsyncNotifierProvider<
          MyReservationsWindowController,
          MyReservationsWindow
        > {
  /// The window a person starts with and the longest one they may ask for.
  MyReservationsWindowControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: personalReadRetry,
        name: r'myReservationsWindowControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationsWindowControllerHash();

  @$internal
  @override
  MyReservationsWindowController create() => MyReservationsWindowController();
}

String _$myReservationsWindowControllerHash() =>
    r'c435e6caf6bb8e78e044f241df24e4752ed982e5';

/// The window a person starts with and the longest one they may ask for.

abstract class _$MyReservationsWindowController
    extends $AsyncNotifier<MyReservationsWindow> {
  FutureOr<MyReservationsWindow> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<MyReservationsWindow>, MyReservationsWindow>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<MyReservationsWindow>,
                MyReservationsWindow
              >,
              AsyncValue<MyReservationsWindow>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// #2553 C3 -- the period of the Past tab: by default the days that end
/// with today, read newest first; changed like the other.

@ProviderFor(MyPastReservationsWindowController)
final myPastReservationsWindowControllerProvider =
    MyPastReservationsWindowControllerProvider._();

/// #2553 C3 -- the period of the Past tab: by default the days that end
/// with today, read newest first; changed like the other.
final class MyPastReservationsWindowControllerProvider
    extends
        $AsyncNotifierProvider<
          MyPastReservationsWindowController,
          MyReservationsWindow
        > {
  /// #2553 C3 -- the period of the Past tab: by default the days that end
  /// with today, read newest first; changed like the other.
  MyPastReservationsWindowControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: personalReadRetry,
        name: r'myPastReservationsWindowControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() =>
      _$myPastReservationsWindowControllerHash();

  @$internal
  @override
  MyPastReservationsWindowController create() =>
      MyPastReservationsWindowController();
}

String _$myPastReservationsWindowControllerHash() =>
    r'1b63cbb45d4863a5654d3dd91074a98e4afbe78b';

/// #2553 C3 -- the period of the Past tab: by default the days that end
/// with today, read newest first; changed like the other.

abstract class _$MyPastReservationsWindowController
    extends $AsyncNotifier<MyReservationsWindow> {
  FutureOr<MyReservationsWindow> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<MyReservationsWindow>, MyReservationsWindow>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<MyReservationsWindow>,
                MyReservationsWindow
              >,
              AsyncValue<MyReservationsWindow>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// #2553 C3 -- the tab and business chosen; kept while the view is shown,
/// through a load-more or a retry.

@ProviderFor(MyReservationsFilterController)
final myReservationsFilterControllerProvider =
    MyReservationsFilterControllerProvider._();

/// #2553 C3 -- the tab and business chosen; kept while the view is shown,
/// through a load-more or a retry.
final class MyReservationsFilterControllerProvider
    extends
        $NotifierProvider<
          MyReservationsFilterController,
          MyReservationsFilter
        > {
  /// #2553 C3 -- the tab and business chosen; kept while the view is shown,
  /// through a load-more or a retry.
  MyReservationsFilterControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myReservationsFilterControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationsFilterControllerHash();

  @$internal
  @override
  MyReservationsFilterController create() => MyReservationsFilterController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MyReservationsFilter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MyReservationsFilter>(value),
    );
  }
}

String _$myReservationsFilterControllerHash() =>
    r'44e64c4ffb9459ecaa656b9749d38558018bd384';

/// #2553 C3 -- the tab and business chosen; kept while the view is shown,
/// through a load-more or a retry.

abstract class _$MyReservationsFilterController
    extends $Notifier<MyReservationsFilter> {
  MyReservationsFilter build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MyReservationsFilter, MyReservationsFilter>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MyReservationsFilter, MyReservationsFilter>,
              MyReservationsFilter,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The composition of one [MyReservationsQuery] (a window): every source's
/// first page read through the bounded reads, each slot emitted as soon as
/// its host answers; [loadMore] and [retry] per host.

@ProviderFor(MyReservationsComposer)
final myReservationsComposerProvider = MyReservationsComposerFamily._();

/// The composition of one [MyReservationsQuery] (a window): every source's
/// first page read through the bounded reads, each slot emitted as soon as
/// its host answers; [loadMore] and [retry] per host.
final class MyReservationsComposerProvider
    extends
        $AsyncNotifierProvider<
          MyReservationsComposer,
          MyReservationsComposition
        > {
  /// The composition of one [MyReservationsQuery] (a window): every source's
  /// first page read through the bounded reads, each slot emitted as soon as
  /// its host answers; [loadMore] and [retry] per host.
  MyReservationsComposerProvider._({
    required MyReservationsComposerFamily super.from,
    required MyReservationsQuery super.argument,
  }) : super(
         retry: personalReadRetry,
         name: r'myReservationsComposerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$myReservationsComposerHash();

  @override
  String toString() {
    return r'myReservationsComposerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  MyReservationsComposer create() => MyReservationsComposer();

  @override
  bool operator ==(Object other) {
    return other is MyReservationsComposerProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$myReservationsComposerHash() =>
    r'e53fac6741c1d6367e1801a30f5bfaad100ffdf9';

/// The composition of one [MyReservationsQuery] (a window): every source's
/// first page read through the bounded reads, each slot emitted as soon as
/// its host answers; [loadMore] and [retry] per host.

final class MyReservationsComposerFamily extends $Family
    with
        $ClassFamilyOverride<
          MyReservationsComposer,
          AsyncValue<MyReservationsComposition>,
          MyReservationsComposition,
          FutureOr<MyReservationsComposition>,
          MyReservationsQuery
        > {
  MyReservationsComposerFamily._()
    : super(
        retry: personalReadRetry,
        name: r'myReservationsComposerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The composition of one [MyReservationsQuery] (a window): every source's
  /// first page read through the bounded reads, each slot emitted as soon as
  /// its host answers; [loadMore] and [retry] per host.

  MyReservationsComposerProvider call(MyReservationsQuery query) =>
      MyReservationsComposerProvider._(argument: query, from: this);

  @override
  String toString() => r'myReservationsComposerProvider';
}

/// The composition of one [MyReservationsQuery] (a window): every source's
/// first page read through the bounded reads, each slot emitted as soon as
/// its host answers; [loadMore] and [retry] per host.

abstract class _$MyReservationsComposer
    extends $AsyncNotifier<MyReservationsComposition> {
  late final _$args = ref.$arg as MyReservationsQuery;
  MyReservationsQuery get query => _$args;

  FutureOr<MyReservationsComposition> build(MyReservationsQuery query);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              AsyncValue<MyReservationsComposition>,
              MyReservationsComposition
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<MyReservationsComposition>,
                MyReservationsComposition
              >,
              AsyncValue<MyReservationsComposition>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
