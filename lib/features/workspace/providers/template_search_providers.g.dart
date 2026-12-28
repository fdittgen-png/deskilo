// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'template_search_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #1659 — the server's paged template search (0283).

@ProviderFor(templateSearchRepository)
final templateSearchRepositoryProvider = TemplateSearchRepositoryProvider._();

/// #1659 — the server's paged template search (0283).

final class TemplateSearchRepositoryProvider
    extends
        $FunctionalProvider<
          TemplateSearchRepository,
          TemplateSearchRepository,
          TemplateSearchRepository
        >
    with $Provider<TemplateSearchRepository> {
  /// #1659 — the server's paged template search (0283).
  TemplateSearchRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'templateSearchRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$templateSearchRepositoryHash();

  @$internal
  @override
  $ProviderElement<TemplateSearchRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TemplateSearchRepository create(Ref ref) {
    return templateSearchRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TemplateSearchRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TemplateSearchRepository>(value),
    );
  }
}

String _$templateSearchRepositoryHash() =>
    r'c7698456cb7fe3b8b960e7e0a37eac6761c59c9e';

/// Whom configurations are shared with, on the server of the selected business.

@ProviderFor(templateSharingRepository)
final templateSharingRepositoryProvider = TemplateSharingRepositoryProvider._();

/// Whom configurations are shared with, on the server of the selected business.

final class TemplateSharingRepositoryProvider
    extends
        $FunctionalProvider<
          TemplateSharingRepository,
          TemplateSharingRepository,
          TemplateSharingRepository
        >
    with $Provider<TemplateSharingRepository> {
  /// Whom configurations are shared with, on the server of the selected business.
  TemplateSharingRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'templateSharingRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$templateSharingRepositoryHash();

  @$internal
  @override
  $ProviderElement<TemplateSharingRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TemplateSharingRepository create(Ref ref) {
    return templateSharingRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TemplateSharingRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TemplateSharingRepository>(value),
    );
  }
}

String _$templateSharingRepositoryHash() =>
    r'4fd71830f0a9b904a6b7d9a8352a077546fac2a0';

/// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.

@ProviderFor(newerTemplateVersions)
final newerTemplateVersionsProvider = NewerTemplateVersionsFamily._();

/// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.

final class NewerTemplateVersionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<NewerTemplateVersion>>,
          List<NewerTemplateVersion>,
          FutureOr<List<NewerTemplateVersion>>
        >
    with
        $FutureModifier<List<NewerTemplateVersion>>,
        $FutureProvider<List<NewerTemplateVersion>> {
  /// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.
  NewerTemplateVersionsProvider._({
    required NewerTemplateVersionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'newerTemplateVersionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$newerTemplateVersionsHash();

  @override
  String toString() {
    return r'newerTemplateVersionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<NewerTemplateVersion>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<NewerTemplateVersion>> create(Ref ref) {
    final argument = this.argument as String;
    return newerTemplateVersions(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is NewerTemplateVersionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$newerTemplateVersionsHash() =>
    r'e853d7c6f67f06061c0f0a8a262f3c7790ddc070';

/// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.

final class NewerTemplateVersionsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<NewerTemplateVersion>>,
          String
        > {
  NewerTemplateVersionsFamily._()
    : super(
        retry: null,
        name: r'newerTemplateVersionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.

  NewerTemplateVersionsProvider call(String workspaceId) =>
      NewerTemplateVersionsProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'newerTemplateVersionsProvider';
}
