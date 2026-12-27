// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'cost_allocation_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(costAllocationRepository)
final costAllocationRepositoryProvider = CostAllocationRepositoryProvider._();

final class CostAllocationRepositoryProvider
    extends
        $FunctionalProvider<
          CostAllocationRepository,
          CostAllocationRepository,
          CostAllocationRepository
        >
    with $Provider<CostAllocationRepository> {
  CostAllocationRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'costAllocationRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$costAllocationRepositoryHash();

  @$internal
  @override
  $ProviderElement<CostAllocationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  CostAllocationRepository create(Ref ref) {
    return costAllocationRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CostAllocationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CostAllocationRepository>(value),
    );
  }
}

String _$costAllocationRepositoryHash() =>
    r'735d7fcb8b35a40bf3f5c780284cf2b709bd6f5d';

/// One read per workspace and months.

@ProviderFor(costAllocation)
final costAllocationProvider = CostAllocationFamily._();

/// One read per workspace and months.

final class CostAllocationProvider
    extends
        $FunctionalProvider<
          AsyncValue<CostAllocationKpi>,
          CostAllocationKpi,
          FutureOr<CostAllocationKpi>
        >
    with
        $FutureModifier<CostAllocationKpi>,
        $FutureProvider<CostAllocationKpi> {
  /// One read per workspace and months.
  CostAllocationProvider._({
    required CostAllocationFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'costAllocationProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$costAllocationHash();

  @override
  String toString() {
    return r'costAllocationProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<CostAllocationKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CostAllocationKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return costAllocation(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is CostAllocationProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$costAllocationHash() => r'f760e86acc7d1005c1973ae3d2c8f6b36b7f16ce';

/// One read per workspace and months.

final class CostAllocationFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<CostAllocationKpi>,
          (String, String, String)
        > {
  CostAllocationFamily._()
    : super(
        retry: kpiRetry,
        name: r'costAllocationProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One read per workspace and months.

  CostAllocationProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => CostAllocationProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'costAllocationProvider';
}

/// #5208 — the shares behind one resource's or one site's amount.

@ProviderFor(costAllocationLines)
final costAllocationLinesProvider = CostAllocationLinesFamily._();

/// #5208 — the shares behind one resource's or one site's amount.

final class CostAllocationLinesProvider
    extends
        $FunctionalProvider<
          AsyncValue<CostAllocationLines>,
          CostAllocationLines,
          FutureOr<CostAllocationLines>
        >
    with
        $FutureModifier<CostAllocationLines>,
        $FutureProvider<CostAllocationLines> {
  /// #5208 — the shares behind one resource's or one site's amount.
  CostAllocationLinesProvider._({
    required CostAllocationLinesFamily super.from,
    required (String, String, String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'costAllocationLinesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$costAllocationLinesHash();

  @override
  String toString() {
    return r'costAllocationLinesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<CostAllocationLines> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CostAllocationLines> create(Ref ref) {
    final argument = this.argument as (String, String, String, String, String);
    return costAllocationLines(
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
    return other is CostAllocationLinesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$costAllocationLinesHash() =>
    r'e856bf0a104428a9ba13392ff2b746c9f5618f5e';

/// #5208 — the shares behind one resource's or one site's amount.

final class CostAllocationLinesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<CostAllocationLines>,
          (String, String, String, String, String)
        > {
  CostAllocationLinesFamily._()
    : super(
        retry: kpiRetry,
        name: r'costAllocationLinesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #5208 — the shares behind one resource's or one site's amount.

  CostAllocationLinesProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
    String resourceKind,
    String resourceId,
  ) => CostAllocationLinesProvider._(
    argument: (workspaceId, fromMonth, toMonth, resourceKind, resourceId),
    from: this,
  );

  @override
  String toString() => r'costAllocationLinesProvider';
}

/// Every revision of the workspace's rules; the editor invalidates it
/// after a save.

@ProviderFor(allocationRules)
final allocationRulesProvider = AllocationRulesFamily._();

/// Every revision of the workspace's rules; the editor invalidates it
/// after a save.

final class AllocationRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AllocationRule>>,
          List<AllocationRule>,
          FutureOr<List<AllocationRule>>
        >
    with
        $FutureModifier<List<AllocationRule>>,
        $FutureProvider<List<AllocationRule>> {
  /// Every revision of the workspace's rules; the editor invalidates it
  /// after a save.
  AllocationRulesProvider._({
    required AllocationRulesFamily super.from,
    required String super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'allocationRulesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$allocationRulesHash();

  @override
  String toString() {
    return r'allocationRulesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<AllocationRule>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<AllocationRule>> create(Ref ref) {
    final argument = this.argument as String;
    return allocationRules(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AllocationRulesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$allocationRulesHash() => r'c32ec8fdbadb815b2675f389f0b9015cf299dc42';

/// Every revision of the workspace's rules; the editor invalidates it
/// after a save.

final class AllocationRulesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<AllocationRule>>, String> {
  AllocationRulesFamily._()
    : super(
        retry: kpiRetry,
        name: r'allocationRulesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Every revision of the workspace's rules; the editor invalidates it
  /// after a save.

  AllocationRulesProvider call(String workspaceId) =>
      AllocationRulesProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'allocationRulesProvider';
}

/// What spreads the rent of one lease; a saved rule and a linked bill make it stale.

@ProviderFor(leaseRentSpread)
final leaseRentSpreadProvider = LeaseRentSpreadFamily._();

/// What spreads the rent of one lease; a saved rule and a linked bill make it stale.

final class LeaseRentSpreadProvider
    extends
        $FunctionalProvider<
          AsyncValue<LeaseRentSpread>,
          LeaseRentSpread,
          FutureOr<LeaseRentSpread>
        >
    with $FutureModifier<LeaseRentSpread>, $FutureProvider<LeaseRentSpread> {
  /// What spreads the rent of one lease; a saved rule and a linked bill make it stale.
  LeaseRentSpreadProvider._({
    required LeaseRentSpreadFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'leaseRentSpreadProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$leaseRentSpreadHash();

  @override
  String toString() {
    return r'leaseRentSpreadProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<LeaseRentSpread> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<LeaseRentSpread> create(Ref ref) {
    final argument = this.argument as (String, String);
    return leaseRentSpread(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is LeaseRentSpreadProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$leaseRentSpreadHash() => r'6b532305225fee62185a101d723229a03efe3261';

/// What spreads the rent of one lease; a saved rule and a linked bill make it stale.

final class LeaseRentSpreadFamily extends $Family
    with
        $FunctionalFamilyOverride<FutureOr<LeaseRentSpread>, (String, String)> {
  LeaseRentSpreadFamily._()
    : super(
        retry: kpiRetry,
        name: r'leaseRentSpreadProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// What spreads the rent of one lease; a saved rule and a linked bill make it stale.

  LeaseRentSpreadProvider call(String workspaceId, String leaseId) =>
      LeaseRentSpreadProvider._(argument: (workspaceId, leaseId), from: this);

  @override
  String toString() => r'leaseRentSpreadProvider';
}
