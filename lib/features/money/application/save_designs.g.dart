// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'save_designs.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The write every page uses that changes a design.

@ProviderFor(saveDesigns)
final saveDesignsProvider = SaveDesignsProvider._();

/// The write every page uses that changes a design.

final class SaveDesignsProvider
    extends $FunctionalProvider<SaveDesigns, SaveDesigns, SaveDesigns>
    with $Provider<SaveDesigns> {
  /// The write every page uses that changes a design.
  SaveDesignsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'saveDesignsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$saveDesignsHash();

  @$internal
  @override
  $ProviderElement<SaveDesigns> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SaveDesigns create(Ref ref) {
    return saveDesigns(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SaveDesigns value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SaveDesigns>(value),
    );
  }
}

String _$saveDesignsHash() => r'bdcefabcf801b393aeaa45d54c9c40be83ec4bab';
