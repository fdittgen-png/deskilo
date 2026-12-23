// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'foreign_site_invoices_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the invoices issued from a site that needs a business of its own are read.

@ProviderFor(foreignSiteInvoicesRepository)
final foreignSiteInvoicesRepositoryProvider =
    ForeignSiteInvoicesRepositoryProvider._();

/// Where the invoices issued from a site that needs a business of its own are read.

final class ForeignSiteInvoicesRepositoryProvider
    extends
        $FunctionalProvider<
          ForeignSiteInvoicesRepository,
          ForeignSiteInvoicesRepository,
          ForeignSiteInvoicesRepository
        >
    with $Provider<ForeignSiteInvoicesRepository> {
  /// Where the invoices issued from a site that needs a business of its own are read.
  ForeignSiteInvoicesRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'foreignSiteInvoicesRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$foreignSiteInvoicesRepositoryHash();

  @$internal
  @override
  $ProviderElement<ForeignSiteInvoicesRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ForeignSiteInvoicesRepository create(Ref ref) {
    return foreignSiteInvoicesRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ForeignSiteInvoicesRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ForeignSiteInvoicesRepository>(
        value,
      ),
    );
  }
}

String _$foreignSiteInvoicesRepositoryHash() =>
    r'e77e7cf36403e1d8a9b2c81f9d829ba5cd2e85bb';

/// The invoices read so far for one business; null when this server has no such list or the reader may not see it.

@ProviderFor(ForeignSiteInvoices)
final foreignSiteInvoicesProvider = ForeignSiteInvoicesFamily._();

/// The invoices read so far for one business; null when this server has no such list or the reader may not see it.
final class ForeignSiteInvoicesProvider
    extends
        $AsyncNotifierProvider<ForeignSiteInvoices, ForeignSiteInvoicePage?> {
  /// The invoices read so far for one business; null when this server has no such list or the reader may not see it.
  ForeignSiteInvoicesProvider._({
    required ForeignSiteInvoicesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'foreignSiteInvoicesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$foreignSiteInvoicesHash();

  @override
  String toString() {
    return r'foreignSiteInvoicesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  ForeignSiteInvoices create() => ForeignSiteInvoices();

  @override
  bool operator ==(Object other) {
    return other is ForeignSiteInvoicesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$foreignSiteInvoicesHash() =>
    r'1087ca1fe7bc137b21bb845c9b80cf8e1026d4b0';

/// The invoices read so far for one business; null when this server has no such list or the reader may not see it.

final class ForeignSiteInvoicesFamily extends $Family
    with
        $ClassFamilyOverride<
          ForeignSiteInvoices,
          AsyncValue<ForeignSiteInvoicePage?>,
          ForeignSiteInvoicePage?,
          FutureOr<ForeignSiteInvoicePage?>,
          String
        > {
  ForeignSiteInvoicesFamily._()
    : super(
        retry: null,
        name: r'foreignSiteInvoicesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The invoices read so far for one business; null when this server has no such list or the reader may not see it.

  ForeignSiteInvoicesProvider call(String workspaceId) =>
      ForeignSiteInvoicesProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'foreignSiteInvoicesProvider';
}

/// The invoices read so far for one business; null when this server has no such list or the reader may not see it.

abstract class _$ForeignSiteInvoices
    extends $AsyncNotifier<ForeignSiteInvoicePage?> {
  late final _$args = ref.$arg as String;
  String get workspaceId => _$args;

  FutureOr<ForeignSiteInvoicePage?> build(String workspaceId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              AsyncValue<ForeignSiteInvoicePage?>,
              ForeignSiteInvoicePage?
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<ForeignSiteInvoicePage?>,
                ForeignSiteInvoicePage?
              >,
              AsyncValue<ForeignSiteInvoicePage?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
