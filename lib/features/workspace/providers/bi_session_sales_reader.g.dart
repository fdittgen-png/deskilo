// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bi_session_sales_reader.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
/// three cards.

@ProviderFor(biSessionSales)
final biSessionSalesProvider = BiSessionSalesFamily._();

/// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
/// three cards.

final class BiSessionSalesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SessionSalesKpi>>,
          List<SessionSalesKpi>,
          FutureOr<List<SessionSalesKpi>>
        >
    with
        $FutureModifier<List<SessionSalesKpi>>,
        $FutureProvider<List<SessionSalesKpi>> {
  /// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
  /// three cards.
  BiSessionSalesProvider._({
    required BiSessionSalesFamily super.from,
    required (
      String,
      BiPeriod,
      BiPeriod?,
      SessionKpiDimension?,
      BiFigureFilter?,
    )
    super.argument,
  }) : super(
         retry: biRetry,
         name: r'biSessionSalesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biSessionSalesHash();

  @override
  String toString() {
    return r'biSessionSalesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<SessionSalesKpi>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<SessionSalesKpi>> create(Ref ref) {
    final argument =
        this.argument
            as (
              String,
              BiPeriod,
              BiPeriod?,
              SessionKpiDimension?,
              BiFigureFilter?,
            );
    return biSessionSales(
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
    return other is BiSessionSalesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biSessionSalesHash() => r'faf49e061f1416371f4402234a5a7593eab53415';

/// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
/// three cards.

final class BiSessionSalesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<SessionSalesKpi>>,
          (String, BiPeriod, BiPeriod?, SessionKpiDimension?, BiFigureFilter?)
        > {
  BiSessionSalesFamily._()
    : super(
        retry: biRetry,
        name: r'biSessionSalesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The answers for [period] and, when there is one, [compared], cut by [cut] and narrowed to [filter]: one read for the
  /// three cards.

  BiSessionSalesProvider call(
    String workspaceId,
    BiPeriod period,
    BiPeriod? compared,
    SessionKpiDimension? cut, [
    BiFigureFilter? filter,
  ]) => BiSessionSalesProvider._(
    argument: (workspaceId, period, compared, cut, filter),
    from: this,
  );

  @override
  String toString() => r'biSessionSalesProvider';
}

/// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
/// three cards.

@ProviderFor(biSessionSalesSeries)
final biSessionSalesSeriesProvider = BiSessionSalesSeriesFamily._();

/// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
/// three cards.

final class BiSessionSalesSeriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<BiBatchEntry>>,
          List<BiBatchEntry>,
          FutureOr<List<BiBatchEntry>>
        >
    with
        $FutureModifier<List<BiBatchEntry>>,
        $FutureProvider<List<BiBatchEntry>> {
  /// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
  /// three cards.
  BiSessionSalesSeriesProvider._({
    required BiSessionSalesSeriesFamily super.from,
    required (String, BiPeriod, int, BiFigureFilter?) super.argument,
  }) : super(
         retry: biRetry,
         name: r'biSessionSalesSeriesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$biSessionSalesSeriesHash();

  @override
  String toString() {
    return r'biSessionSalesSeriesProvider'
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
    final argument = this.argument as (String, BiPeriod, int, BiFigureFilter?);
    return biSessionSalesSeries(
      ref,
      argument.$1,
      argument.$2,
      argument.$3,
      argument.$4,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BiSessionSalesSeriesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$biSessionSalesSeriesHash() =>
    r'3f459fca681ca848839c68aa773a626f8ec4e452';

/// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
/// three cards.

final class BiSessionSalesSeriesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<BiBatchEntry>>,
          (String, BiPeriod, int, BiFigureFilter?)
        > {
  BiSessionSalesSeriesFamily._()
    : super(
        retry: biRetry,
        name: r'biSessionSalesSeriesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The answers for the [count] periods ending at [end], narrowed to [filter], oldest first: one read, shared by the
  /// three cards.

  BiSessionSalesSeriesProvider call(
    String workspaceId,
    BiPeriod end,
    int count, [
    BiFigureFilter? filter,
  ]) => BiSessionSalesSeriesProvider._(
    argument: (workspaceId, end, count, filter),
    from: this,
  );

  @override
  String toString() => r'biSessionSalesSeriesProvider';
}
