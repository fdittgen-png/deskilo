// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'money_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #739 — a member's deal (default, active, pending). The server logs
/// a read by anyone but the member; the provider is per member so the
/// admin's sheet and the member's own card never share a cache entry.

@ProviderFor(priceNegotiation)
final priceNegotiationProvider = PriceNegotiationFamily._();

/// #739 — a member's deal (default, active, pending). The server logs
/// a read by anyone but the member; the provider is per member so the
/// admin's sheet and the member's own card never share a cache entry.

final class PriceNegotiationProvider
    extends
        $FunctionalProvider<
          AsyncValue<PriceNegotiation>,
          PriceNegotiation,
          FutureOr<PriceNegotiation>
        >
    with $FutureModifier<PriceNegotiation>, $FutureProvider<PriceNegotiation> {
  /// #739 — a member's deal (default, active, pending). The server logs
  /// a read by anyone but the member; the provider is per member so the
  /// admin's sheet and the member's own card never share a cache entry.
  PriceNegotiationProvider._({
    required PriceNegotiationFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'priceNegotiationProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$priceNegotiationHash();

  @override
  String toString() {
    return r'priceNegotiationProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PriceNegotiation> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PriceNegotiation> create(Ref ref) {
    final argument = this.argument as String;
    return priceNegotiation(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PriceNegotiationProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$priceNegotiationHash() => r'0eb11626e8ddac701d1cd099bdb71ce849c1422c';

/// #739 — a member's deal (default, active, pending). The server logs
/// a read by anyone but the member; the provider is per member so the
/// admin's sheet and the member's own card never share a cache entry.

final class PriceNegotiationFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PriceNegotiation>, String> {
  PriceNegotiationFamily._()
    : super(
        retry: null,
        name: r'priceNegotiationProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #739 — a member's deal (default, active, pending). The server logs
  /// a read by anyone but the member; the provider is per member so the
  /// admin's sheet and the member's own card never share a cache entry.

  PriceNegotiationProvider call(String memberId) =>
      PriceNegotiationProvider._(argument: memberId, from: this);

  @override
  String toString() => r'priceNegotiationProvider';
}

/// #870 — is the seller a non-profit association? It decides what the
/// recurring position is CALLED on every surface (a participation, not a
/// subscription); one place, because the wording has tax consequences.

@ProviderFor(sellerIsAssociation)
final sellerIsAssociationProvider = SellerIsAssociationProvider._();

/// #870 — is the seller a non-profit association? It decides what the
/// recurring position is CALLED on every surface (a participation, not a
/// subscription); one place, because the wording has tax consequences.

final class SellerIsAssociationProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// #870 — is the seller a non-profit association? It decides what the
  /// recurring position is CALLED on every surface (a participation, not a
  /// subscription); one place, because the wording has tax consequences.
  SellerIsAssociationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sellerIsAssociationProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sellerIsAssociationHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return sellerIsAssociation(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sellerIsAssociationHash() =>
    r'9fce76d674efe81cef64e01f9516642451386574';

/// #925 — every number series of the active workspace, one per journal.

@ProviderFor(numberSequences)
final numberSequencesProvider = NumberSequencesProvider._();

/// #925 — every number series of the active workspace, one per journal.

final class NumberSequencesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<NumberSequence>>,
          List<NumberSequence>,
          FutureOr<List<NumberSequence>>
        >
    with
        $FutureModifier<List<NumberSequence>>,
        $FutureProvider<List<NumberSequence>> {
  /// #925 — every number series of the active workspace, one per journal.
  NumberSequencesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'numberSequencesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$numberSequencesHash();

  @$internal
  @override
  $FutureProviderElement<List<NumberSequence>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<NumberSequence>> create(Ref ref) {
    return numberSequences(ref);
  }
}

String _$numberSequencesHash() => r'ca6a2e28fda0e8fafe19378dd9d1fab142026845';

/// #934 — the workspace's status over a range of months.

@ProviderFor(workspaceStatus)
final workspaceStatusProvider = WorkspaceStatusFamily._();

/// #934 — the workspace's status over a range of months.

final class WorkspaceStatusProvider
    extends
        $FunctionalProvider<
          AsyncValue<WorkspaceStatus>,
          WorkspaceStatus,
          FutureOr<WorkspaceStatus>
        >
    with $FutureModifier<WorkspaceStatus>, $FutureProvider<WorkspaceStatus> {
  /// #934 — the workspace's status over a range of months.
  WorkspaceStatusProvider._({
    required WorkspaceStatusFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'workspaceStatusProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$workspaceStatusHash();

  @override
  String toString() {
    return r'workspaceStatusProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<WorkspaceStatus> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<WorkspaceStatus> create(Ref ref) {
    final argument = this.argument as (String, String);
    return workspaceStatus(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is WorkspaceStatusProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$workspaceStatusHash() => r'fcc3b5751a2ac7fdabd6ad1b4afb4bb10a3f5f80';

/// #934 — the workspace's status over a range of months.

final class WorkspaceStatusFamily extends $Family
    with
        $FunctionalFamilyOverride<FutureOr<WorkspaceStatus>, (String, String)> {
  WorkspaceStatusFamily._()
    : super(
        retry: null,
        name: r'workspaceStatusProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #934 — the workspace's status over a range of months.

  WorkspaceStatusProvider call(String from, String to) =>
      WorkspaceStatusProvider._(argument: (from, to), from: this);

  @override
  String toString() => r'workspaceStatusProvider';
}

/// #934 — the remembered repartition rule.

@ProviderFor(repartitionRule)
final repartitionRuleProvider = RepartitionRuleProvider._();

/// #934 — the remembered repartition rule.

final class RepartitionRuleProvider
    extends
        $FunctionalProvider<
          AsyncValue<RepartitionRule>,
          RepartitionRule,
          FutureOr<RepartitionRule>
        >
    with $FutureModifier<RepartitionRule>, $FutureProvider<RepartitionRule> {
  /// #934 — the remembered repartition rule.
  RepartitionRuleProvider._()
    : super(
        from: null,
        argument: null,
        retry: noPolicyRetry,
        name: r'repartitionRuleProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$repartitionRuleHash();

  @$internal
  @override
  $FutureProviderElement<RepartitionRule> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<RepartitionRule> create(Ref ref) {
    return repartitionRule(ref);
  }
}

String _$repartitionRuleHash() => r'5dc738c66a6074d0f67d592582f1d7b811c061cb';

/// member id -> name, for the lists that name a member (the To-pay claims).

@ProviderFor(memberLabels)
final memberLabelsProvider = MemberLabelsProvider._();

/// member id -> name, for the lists that name a member (the To-pay claims).

final class MemberLabelsProvider
    extends
        $FunctionalProvider<
          Map<String, String>,
          Map<String, String>,
          Map<String, String>
        >
    with $Provider<Map<String, String>> {
  /// member id -> name, for the lists that name a member (the To-pay claims).
  MemberLabelsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'memberLabelsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$memberLabelsHash();

  @$internal
  @override
  $ProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Map<String, String> create(Ref ref) {
    return memberLabels(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, String>>(value),
    );
  }
}

String _$memberLabelsHash() => r'76c59132996a9bc5143d82741228e6e02cbc7eed';
