// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'give_template_reach.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The write of who may read a configuration.

@ProviderFor(giveTemplateReach)
final giveTemplateReachProvider = GiveTemplateReachProvider._();

/// The write of who may read a configuration.

final class GiveTemplateReachProvider
    extends
        $FunctionalProvider<
          GiveTemplateReach,
          GiveTemplateReach,
          GiveTemplateReach
        >
    with $Provider<GiveTemplateReach> {
  /// The write of who may read a configuration.
  GiveTemplateReachProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'giveTemplateReachProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$giveTemplateReachHash();

  @$internal
  @override
  $ProviderElement<GiveTemplateReach> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  GiveTemplateReach create(Ref ref) {
    return giveTemplateReach(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GiveTemplateReach value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GiveTemplateReach>(value),
    );
  }
}

String _$giveTemplateReachHash() => r'176a39e58d433c7aa87d4cc3db9d83e1b86f559f';
