// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bi_session_reader.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
/// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.

@ProviderFor(biSessionsHeld)
final biSessionsHeldProvider = BiSessionsHeldFamily._();

/// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
/// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.

final class BiSessionsHeldProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SessionsHeldKpi>>,
          List<SessionsHeldKpi>,
          FutureOr<List<SessionsHeldKpi>>
        >
    with
        $FutureModifier<List<SessionsHeldKpi>>,
        $FutureProvider<List<SessionsHeldKpi>> {
  /// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
  /// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.
  BiSessionsHeldProvider._({
    required BiSessionsHeldFamily super.from,
    required (String, BiPeriod, BiPeriod?, SessionKpiDimension?) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biSessionsHeldProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biSessionsHeldHash();

  @override
  String toString() {
    return r'biSessionsHeldProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<SessionsHeldKpi>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<SessionsHeldKpi>> create(Ref ref) {
    final argument =
        this.argument as (String, BiPeriod, BiPeriod?, SessionKpiDimension?);
    return biSessionsHeld(
      ref,
      argument.$1,
      argument.$2,
      argument.$3,
      argument.$4,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BiSessionsHeldProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biSessionsHeldHash() => r'bf9e98b1c4b4f028b99c9414a30f0c65e14a35e9';

/// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
/// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.

final class BiSessionsHeldFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<SessionsHeldKpi>>,
          (String, BiPeriod, BiPeriod?, SessionKpiDimension?)
        > {
  BiSessionsHeldFamily._()
    : super(
        retry: biRetry,
        name: r'biSessionsHeldProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The answers for [period] and, when there is one, [compared], cut by [cut]: one read for the five cards. The cut by
  /// teacher is refused before anything is asked when the reader may not see people; the server refuses it again.

  BiSessionsHeldProvider call(
    String workspaceId,
    BiPeriod period,
    BiPeriod? compared,
    SessionKpiDimension? cut,
  ) => BiSessionsHeldProvider._(
    argument: (workspaceId, period, compared, cut),
    from: this,
  );

  @override
  String toString() => r'biSessionsHeldProvider';
}

/// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.

@ProviderFor(biSessionsSeries)
final biSessionsSeriesProvider = BiSessionsSeriesFamily._();

/// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.

final class BiSessionsSeriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<BiBatchEntry>>,
          List<BiBatchEntry>,
          FutureOr<List<BiBatchEntry>>
        >
    with
        $FutureModifier<List<BiBatchEntry>>,
        $FutureProvider<List<BiBatchEntry>> {
  /// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.
  BiSessionsSeriesProvider._({
    required BiSessionsSeriesFamily super.from,
    required (String, BiPeriod, int) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biSessionsSeriesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biSessionsSeriesHash();

  @override
  String toString() {
    return r'biSessionsSeriesProvider'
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
    final argument = this.argument as (String, BiPeriod, int);
    return biSessionsSeries(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is BiSessionsSeriesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biSessionsSeriesHash() => r'e239df6205f208d5b66c2538908869b9502aa96b';

/// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.

final class BiSessionsSeriesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<BiBatchEntry>>,
          (String, BiPeriod, int)
        > {
  BiSessionsSeriesFamily._()
    : super(
        retry: biRetry,
        name: r'biSessionsSeriesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The whole answers for the [count] periods ending at [end], oldest first: one read, shared by the five cards.

  BiSessionsSeriesProvider call(String workspaceId, BiPeriod end, int count) =>
      BiSessionsSeriesProvider._(
        argument: (workspaceId, end, count),
        from: this,
      );

  @override
  String toString() => r'biSessionsSeriesProvider';
}
