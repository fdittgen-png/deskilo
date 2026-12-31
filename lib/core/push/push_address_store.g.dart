// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'push_address_store.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(pushAddressStore)
final pushAddressStoreProvider = PushAddressStoreProvider._();

final class PushAddressStoreProvider
    extends
        $FunctionalProvider<
          PushAddressStore,
          PushAddressStore,
          PushAddressStore
        >
    with $Provider<PushAddressStore> {
  PushAddressStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushAddressStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushAddressStoreHash();

  @$internal
  @override
  $ProviderElement<PushAddressStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PushAddressStore create(Ref ref) {
    return pushAddressStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushAddressStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushAddressStore>(value),
    );
  }
}

String _$pushAddressStoreHash() => r'1337d3ed4624fa5455993ea06e33254bc9fb8171';
