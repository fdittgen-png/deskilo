// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'business_capacities_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
/// A failed read is an error the page names. A saved "Who sees me" choice reads it again (VisibilityEditing).

@ProviderFor(businessCapacities)
final businessCapacitiesProvider = BusinessCapacitiesProvider._();

/// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
/// A failed read is an error the page names. A saved "Who sees me" choice reads it again (VisibilityEditing).

final class BusinessCapacitiesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<KnowingBusiness>>,
          List<KnowingBusiness>,
          FutureOr<List<KnowingBusiness>>
        >
    with
        $FutureModifier<List<KnowingBusiness>>,
        $FutureProvider<List<KnowingBusiness>> {
  /// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
  /// A failed read is an error the page names. A saved "Who sees me" choice reads it again (VisibilityEditing).
  BusinessCapacitiesProvider._()
    : super(
        from: null,
        argument: null,
        retry: meReadRetry,
        name: r'businessCapacitiesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$businessCapacitiesHash();

  @$internal
  @override
  $FutureProviderElement<List<KnowingBusiness>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<KnowingBusiness>> create(Ref ref) {
    return businessCapacities(ref);
  }
}

String _$businessCapacitiesHash() =>
    r'3c1f9548bee5539d7bb5968d9a1565893799f8ef';
