// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'business_capacities_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
/// A failed read is an error the page names. It is read again when the choices of "Who sees me" have changed.

@ProviderFor(businessCapacities)
final businessCapacitiesProvider = BusinessCapacitiesProvider._();

/// Every business of my personal home that knows me, with its capacities and what reaches it; none while signed out.
/// A failed read is an error the page names. It is read again when the choices of "Who sees me" have changed.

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
  /// A failed read is an error the page names. It is read again when the choices of "Who sees me" have changed.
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
    r'06ab7b0501f3cdc528031d28d519c7fd4ca73939';
