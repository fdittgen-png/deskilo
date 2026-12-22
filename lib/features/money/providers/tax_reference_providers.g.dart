// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tax_reference_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #2477 -- the tax reference store: read and (platform owners) written.

@ProviderFor(taxReferenceRepository)
final taxReferenceRepositoryProvider = TaxReferenceRepositoryProvider._();

/// #2477 -- the tax reference store: read and (platform owners) written.

final class TaxReferenceRepositoryProvider
    extends
        $FunctionalProvider<
          TaxReferenceStore,
          TaxReferenceStore,
          TaxReferenceStore
        >
    with $Provider<TaxReferenceStore> {
  /// #2477 -- the tax reference store: read and (platform owners) written.
  TaxReferenceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'taxReferenceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$taxReferenceRepositoryHash();

  @$internal
  @override
  $ProviderElement<TaxReferenceStore> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TaxReferenceStore create(Ref ref) {
    return taxReferenceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TaxReferenceStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TaxReferenceStore>(value),
    );
  }
}

String _$taxReferenceRepositoryHash() =>
    r'ea32837b4647d70085b3807106b03d5073ce2a15';

/// Creating a new version (the form's decision).

@ProviderFor(taxReferenceCommands)
final taxReferenceCommandsProvider = TaxReferenceCommandsProvider._();

/// Creating a new version (the form's decision).

final class TaxReferenceCommandsProvider
    extends
        $FunctionalProvider<
          TaxReferenceCommands,
          TaxReferenceCommands,
          TaxReferenceCommands
        >
    with $Provider<TaxReferenceCommands> {
  /// Creating a new version (the form's decision).
  TaxReferenceCommandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'taxReferenceCommandsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$taxReferenceCommandsHash();

  @$internal
  @override
  $ProviderElement<TaxReferenceCommands> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TaxReferenceCommands create(Ref ref) {
    return taxReferenceCommands(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TaxReferenceCommands value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TaxReferenceCommands>(value),
    );
  }
}

String _$taxReferenceCommandsHash() =>
    r'6ab7ddb069673161fc2277636a7164009f1cfe77';

/// The store, falling back to the copy bundled with the app when the
/// installation cannot answer, and completed from it where a country's rule of
/// when the tax falls due is missing.

@ProviderFor(taxReferenceSource)
final taxReferenceSourceProvider = TaxReferenceSourceProvider._();

/// The store, falling back to the copy bundled with the app when the
/// installation cannot answer, and completed from it where a country's rule of
/// when the tax falls due is missing.

final class TaxReferenceSourceProvider
    extends
        $FunctionalProvider<
          TaxReferenceSource,
          TaxReferenceSource,
          TaxReferenceSource
        >
    with $Provider<TaxReferenceSource> {
  /// The store, falling back to the copy bundled with the app when the
  /// installation cannot answer, and completed from it where a country's rule of
  /// when the tax falls due is missing.
  TaxReferenceSourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'taxReferenceSourceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$taxReferenceSourceHash();

  @$internal
  @override
  $ProviderElement<TaxReferenceSource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TaxReferenceSource create(Ref ref) {
    return taxReferenceSource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TaxReferenceSource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TaxReferenceSource>(value),
    );
  }
}

String _$taxReferenceSourceHash() =>
    r'a411eeaa3718f8bb0a95a6b83de5e9d4deb71a86';

/// Every version of every reference value, for the signed-in person on the
/// installation they are connected to. A different person re-reads it (the
/// provider watches the session); a write invalidates it.

@ProviderFor(taxReferenceSet)
final taxReferenceSetProvider = TaxReferenceSetProvider._();

/// Every version of every reference value, for the signed-in person on the
/// installation they are connected to. A different person re-reads it (the
/// provider watches the session); a write invalidates it.

final class TaxReferenceSetProvider
    extends
        $FunctionalProvider<
          AsyncValue<TaxReferenceSet>,
          TaxReferenceSet,
          FutureOr<TaxReferenceSet>
        >
    with $FutureModifier<TaxReferenceSet>, $FutureProvider<TaxReferenceSet> {
  /// Every version of every reference value, for the signed-in person on the
  /// installation they are connected to. A different person re-reads it (the
  /// provider watches the session); a write invalidates it.
  TaxReferenceSetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'taxReferenceSetProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$taxReferenceSetHash();

  @$internal
  @override
  $FutureProviderElement<TaxReferenceSet> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<TaxReferenceSet> create(Ref ref) {
    return taxReferenceSet(ref);
  }
}

String _$taxReferenceSetHash() => r'61b820098fba461e0615d6a7e880ce77eeaf12bc';
