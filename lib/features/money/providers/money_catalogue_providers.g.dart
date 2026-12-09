// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'money_catalogue_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Fee bands of the current workspace, ordered by from_pct (#128).

@ProviderFor(feeBands)
final feeBandsProvider = FeeBandsProvider._();

/// Fee bands of the current workspace, ordered by from_pct (#128).

final class FeeBandsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<FeeBand>>,
          List<FeeBand>,
          FutureOr<List<FeeBand>>
        >
    with $FutureModifier<List<FeeBand>>, $FutureProvider<List<FeeBand>> {
  /// Fee bands of the current workspace, ordered by from_pct (#128).
  FeeBandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feeBandsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feeBandsHash();

  @$internal
  @override
  $FutureProviderElement<List<FeeBand>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<FeeBand>> create(Ref ref) {
    return feeBands(ref);
  }
}

String _$feeBandsHash() => r'6b0fb5c0d9b3cbd1fbbfc18fe726775f1426a6d1';

/// Offered subscription levels of the current workspace (#128).

@ProviderFor(subscriptionLevels)
final subscriptionLevelsProvider = SubscriptionLevelsProvider._();

/// Offered subscription levels of the current workspace (#128).

final class SubscriptionLevelsProvider
    extends
        $FunctionalProvider<
          AsyncValue<SubscriptionLevels>,
          SubscriptionLevels,
          FutureOr<SubscriptionLevels>
        >
    with
        $FutureModifier<SubscriptionLevels>,
        $FutureProvider<SubscriptionLevels> {
  /// Offered subscription levels of the current workspace (#128).
  SubscriptionLevelsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'subscriptionLevelsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$subscriptionLevelsHash();

  @$internal
  @override
  $FutureProviderElement<SubscriptionLevels> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SubscriptionLevels> create(Ref ref) {
    return subscriptionLevels(ref);
  }
}

String _$subscriptionLevelsHash() =>
    r'85bda4a8f3f16fa9c131b5a4ae5db9aa7b5b73c6';

/// Active consumable services of the current workspace (#123).

@ProviderFor(services)
final servicesProvider = ServicesProvider._();

/// Active consumable services of the current workspace (#123).

final class ServicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ServiceItem>>,
          List<ServiceItem>,
          FutureOr<List<ServiceItem>>
        >
    with
        $FutureModifier<List<ServiceItem>>,
        $FutureProvider<List<ServiceItem>> {
  /// Active consumable services of the current workspace (#123).
  ServicesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'servicesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$servicesHash();

  @$internal
  @override
  $FutureProviderElement<List<ServiceItem>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ServiceItem>> create(Ref ref) {
    return services(ref);
  }
}

String _$servicesHash() => r'a91b14d5cac9a3715400ef7a0792e50f6285ee3d';

/// Every service incl. deactivated ones — the owner's catalog editor (#123).

@ProviderFor(allServices)
final allServicesProvider = AllServicesProvider._();

/// Every service incl. deactivated ones — the owner's catalog editor (#123).

final class AllServicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ServiceItem>>,
          List<ServiceItem>,
          FutureOr<List<ServiceItem>>
        >
    with
        $FutureModifier<List<ServiceItem>>,
        $FutureProvider<List<ServiceItem>> {
  /// Every service incl. deactivated ones — the owner's catalog editor (#123).
  AllServicesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'allServicesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$allServicesHash();

  @$internal
  @override
  $FutureProviderElement<List<ServiceItem>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ServiceItem>> create(Ref ref) {
    return allServices(ref);
  }
}

String _$allServicesHash() => r'71cfc13cd7e2b3cb33bea100ac4a97760f2aa102';

/// Active day packages of the current workspace — the member buy sheet
/// (migration 0042).

@ProviderFor(packages)
final packagesProvider = PackagesProvider._();

/// Active day packages of the current workspace — the member buy sheet
/// (migration 0042).

final class PackagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Package>>,
          List<Package>,
          FutureOr<List<Package>>
        >
    with $FutureModifier<List<Package>>, $FutureProvider<List<Package>> {
  /// Active day packages of the current workspace — the member buy sheet
  /// (migration 0042).
  PackagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'packagesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$packagesHash();

  @$internal
  @override
  $FutureProviderElement<List<Package>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Package>> create(Ref ref) {
    return packages(ref);
  }
}

String _$packagesHash() => r'04ce4145191d331e9535c83998d0a1588e617e96';

/// Every package incl. deactivated ones — the owner's package editor.

@ProviderFor(allPackages)
final allPackagesProvider = AllPackagesProvider._();

/// Every package incl. deactivated ones — the owner's package editor.

final class AllPackagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Package>>,
          List<Package>,
          FutureOr<List<Package>>
        >
    with $FutureModifier<List<Package>>, $FutureProvider<List<Package>> {
  /// Every package incl. deactivated ones — the owner's package editor.
  AllPackagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'allPackagesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$allPackagesHash();

  @$internal
  @override
  $FutureProviderElement<List<Package>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Package>> create(Ref ref) {
    return allPackages(ref);
  }
}

String _$allPackagesHash() => r'3b82824476c48588717333037ea7aeacff8e1fca';

/// The workspace's VAT rates (0072). Member-readable: the rate is on the
/// bill and on every invoice, so it is not owner-only data.
///
/// Empty means VAT is off — every amount is then whatever the workspace's
/// regime says it is, and nothing about the bill changes.

@ProviderFor(vatRates)
final vatRatesProvider = VatRatesProvider._();

/// The workspace's VAT rates (0072). Member-readable: the rate is on the
/// bill and on every invoice, so it is not owner-only data.
///
/// Empty means VAT is off — every amount is then whatever the workspace's
/// regime says it is, and nothing about the bill changes.

final class VatRatesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VatRate>>,
          List<VatRate>,
          FutureOr<List<VatRate>>
        >
    with $FutureModifier<List<VatRate>>, $FutureProvider<List<VatRate>> {
  /// The workspace's VAT rates (0072). Member-readable: the rate is on the
  /// bill and on every invoice, so it is not owner-only data.
  ///
  /// Empty means VAT is off — every amount is then whatever the workspace's
  /// regime says it is, and nothing about the bill changes.
  VatRatesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vatRatesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vatRatesHash();

  @$internal
  @override
  $FutureProviderElement<List<VatRate>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<VatRate>> create(Ref ref) {
    return vatRates(ref);
  }
}

String _$vatRatesHash() => r'332b811e91f49e8ec19a4c48800ed6b9eaceb37e';
