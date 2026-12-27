// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_brand_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #1277 S3 — renaming a word, as a decision rather than a repository
/// call (ADR 0024).
///
/// The wording editor is a ROUTE, so nothing can hand it a command the
/// way `availability_screen` hands one to the holidays sheet. This is
/// the seam instead: the provider owns the wiring, the widget says what
/// the owner asked for, and `WordingTerms` decides which write that is.

@ProviderFor(wordingTerms)
final wordingTermsProvider = WordingTermsProvider._();

/// #1277 S3 — renaming a word, as a decision rather than a repository
/// call (ADR 0024).
///
/// The wording editor is a ROUTE, so nothing can hand it a command the
/// way `availability_screen` hands one to the holidays sheet. This is
/// the seam instead: the provider owns the wiring, the widget says what
/// the owner asked for, and `WordingTerms` decides which write that is.

final class WordingTermsProvider
    extends $FunctionalProvider<WordingTerms, WordingTerms, WordingTerms>
    with $Provider<WordingTerms> {
  /// #1277 S3 — renaming a word, as a decision rather than a repository
  /// call (ADR 0024).
  ///
  /// The wording editor is a ROUTE, so nothing can hand it a command the
  /// way `availability_screen` hands one to the holidays sheet. This is
  /// the seam instead: the provider owns the wiring, the widget says what
  /// the owner asked for, and `WordingTerms` decides which write that is.
  WordingTermsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'wordingTermsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$wordingTermsHash();

  @$internal
  @override
  $ProviderElement<WordingTerms> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WordingTerms create(Ref ref) {
    return wordingTerms(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WordingTerms value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WordingTerms>(value),
    );
  }
}

String _$wordingTermsHash() => r'0679271af9729a2b06ad2b402ec8316756281bfd';

/// #1289 — the decision to give this space its own colour. The contrast
/// check is the app's one implementation (`DeskiloTheme.refusals`),
/// handed in here so `application/` stays pure Dart.

@ProviderFor(workspaceColours)
final workspaceColoursProvider = WorkspaceColoursProvider._();

/// #1289 — the decision to give this space its own colour. The contrast
/// check is the app's one implementation (`DeskiloTheme.refusals`),
/// handed in here so `application/` stays pure Dart.

final class WorkspaceColoursProvider
    extends
        $FunctionalProvider<
          WorkspaceColours,
          WorkspaceColours,
          WorkspaceColours
        >
    with $Provider<WorkspaceColours> {
  /// #1289 — the decision to give this space its own colour. The contrast
  /// check is the app's one implementation (`DeskiloTheme.refusals`),
  /// handed in here so `application/` stays pure Dart.
  WorkspaceColoursProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceColoursProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceColoursHash();

  @$internal
  @override
  $ProviderElement<WorkspaceColours> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WorkspaceColours create(Ref ref) {
    return workspaceColours(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WorkspaceColours value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WorkspaceColours>(value),
    );
  }
}

String _$workspaceColoursHash() => r'46fc158f4b53c1b99d72050628f81618ae6f4361';

/// #1277 — the active workspace's own words for allow-listed product
/// terms, `{locale: {key: text}}`.
///
/// Empty in three cases, all of which render the product's own wording:
/// the feature is off, no workspace is selected, or the space renamed
/// nothing. The FLAG is checked here rather than at the 33 call sites —
/// a gate threaded through every legend label and tab title would be a
/// gate nobody could see.
///
/// The words are asked for only where the function is on, so it is held until that is known.

@ProviderFor(lexicon)
final lexiconProvider = LexiconProvider._();

/// #1277 — the active workspace's own words for allow-listed product
/// terms, `{locale: {key: text}}`.
///
/// Empty in three cases, all of which render the product's own wording:
/// the feature is off, no workspace is selected, or the space renamed
/// nothing. The FLAG is checked here rather than at the 33 call sites —
/// a gate threaded through every legend label and tab title would be a
/// gate nobody could see.
///
/// The words are asked for only where the function is on, so it is held until that is known.

final class LexiconProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, dynamic>>,
          Map<String, dynamic>,
          FutureOr<Map<String, dynamic>>
        >
    with
        $FutureModifier<Map<String, dynamic>>,
        $FutureProvider<Map<String, dynamic>> {
  /// #1277 — the active workspace's own words for allow-listed product
  /// terms, `{locale: {key: text}}`.
  ///
  /// Empty in three cases, all of which render the product's own wording:
  /// the feature is off, no workspace is selected, or the space renamed
  /// nothing. The FLAG is checked here rather than at the 33 call sites —
  /// a gate threaded through every legend label and tab title would be a
  /// gate nobody could see.
  ///
  /// The words are asked for only where the function is on, so it is held until that is known.
  LexiconProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lexiconProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lexiconHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, dynamic>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, dynamic>> create(Ref ref) {
    return lexicon(ref);
  }
}

String _$lexiconHash() => r'fb165f670bbaadc293caa05544de3eea4ea4b098';

/// #1289 — the active workspace's brand seed (opaque ARGB), or null for
/// the product's own palette: null while the flag is off, while nothing
/// is loaded yet, and for a workspace that chose nothing. The theme reads
/// this and nothing else, so a test that injects no workspace sees the
/// product colours — branding is off by default in tests by construction.

@ProviderFor(workspaceBrandSeed)
final workspaceBrandSeedProvider = WorkspaceBrandSeedProvider._();

/// #1289 — the active workspace's brand seed (opaque ARGB), or null for
/// the product's own palette: null while the flag is off, while nothing
/// is loaded yet, and for a workspace that chose nothing. The theme reads
/// this and nothing else, so a test that injects no workspace sees the
/// product colours — branding is off by default in tests by construction.

final class WorkspaceBrandSeedProvider
    extends $FunctionalProvider<int?, int?, int?>
    with $Provider<int?> {
  /// #1289 — the active workspace's brand seed (opaque ARGB), or null for
  /// the product's own palette: null while the flag is off, while nothing
  /// is loaded yet, and for a workspace that chose nothing. The theme reads
  /// this and nothing else, so a test that injects no workspace sees the
  /// product colours — branding is off by default in tests by construction.
  WorkspaceBrandSeedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceBrandSeedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceBrandSeedHash();

  @$internal
  @override
  $ProviderElement<int?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int? create(Ref ref) {
    return workspaceBrandSeed(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int?>(value),
    );
  }
}

String _$workspaceBrandSeedHash() =>
    r'2c79ad4af1690dfc3228e144aa89ec9c4729ec19';

/// #1289 — the workspace's own office fills, empty for the product's
/// palette. Same gate as the seed: off the flag, and off a workspace
/// that chose nothing, the plan paints exactly as it always has.

@ProviderFor(workspaceOfficePalette)
final workspaceOfficePaletteProvider = WorkspaceOfficePaletteProvider._();

/// #1289 — the workspace's own office fills, empty for the product's
/// palette. Same gate as the seed: off the flag, and off a workspace
/// that chose nothing, the plan paints exactly as it always has.

final class WorkspaceOfficePaletteProvider
    extends $FunctionalProvider<List<Color>, List<Color>, List<Color>>
    with $Provider<List<Color>> {
  /// #1289 — the workspace's own office fills, empty for the product's
  /// palette. Same gate as the seed: off the flag, and off a workspace
  /// that chose nothing, the plan paints exactly as it always has.
  WorkspaceOfficePaletteProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceOfficePaletteProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceOfficePaletteHash();

  @$internal
  @override
  $ProviderElement<List<Color>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  List<Color> create(Ref ref) {
    return workspaceOfficePalette(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<Color> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<Color>>(value),
    );
  }
}

String _$workspaceOfficePaletteHash() =>
    r'779fc713f7248d5558aa6e267ff4b154c2c53f86';

/// One workspace's emblem, or null when it has none. Which business is meant is no matter of taste, so the picture
/// needs no switch: colours, pattern and palettes keep theirs. Kept alive and keyed, so the drawer and the switcher share
/// one download per space rather than one per widget.

@ProviderFor(workspaceEmblemOf)
final workspaceEmblemOfProvider = WorkspaceEmblemOfFamily._();

/// One workspace's emblem, or null when it has none. Which business is meant is no matter of taste, so the picture
/// needs no switch: colours, pattern and palettes keep theirs. Kept alive and keyed, so the drawer and the switcher share
/// one download per space rather than one per widget.

final class WorkspaceEmblemOfProvider
    extends
        $FunctionalProvider<
          AsyncValue<Uint8List?>,
          Uint8List?,
          FutureOr<Uint8List?>
        >
    with $FutureModifier<Uint8List?>, $FutureProvider<Uint8List?> {
  /// One workspace's emblem, or null when it has none. Which business is meant is no matter of taste, so the picture
  /// needs no switch: colours, pattern and palettes keep theirs. Kept alive and keyed, so the drawer and the switcher share
  /// one download per space rather than one per widget.
  WorkspaceEmblemOfProvider._({
    required WorkspaceEmblemOfFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'workspaceEmblemOfProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$workspaceEmblemOfHash();

  @override
  String toString() {
    return r'workspaceEmblemOfProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Uint8List?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Uint8List?> create(Ref ref) {
    final argument = this.argument as String;
    return workspaceEmblemOf(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WorkspaceEmblemOfProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$workspaceEmblemOfHash() => r'88bea37160caa14a3147b29649e16784215b59db';

/// One workspace's emblem, or null when it has none. Which business is meant is no matter of taste, so the picture
/// needs no switch: colours, pattern and palettes keep theirs. Kept alive and keyed, so the drawer and the switcher share
/// one download per space rather than one per widget.

final class WorkspaceEmblemOfFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Uint8List?>, String> {
  WorkspaceEmblemOfFamily._()
    : super(
        retry: null,
        name: r'workspaceEmblemOfProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// One workspace's emblem, or null when it has none. Which business is meant is no matter of taste, so the picture
  /// needs no switch: colours, pattern and palettes keep theirs. Kept alive and keyed, so the drawer and the switcher share
  /// one download per space rather than one per widget.

  WorkspaceEmblemOfProvider call(String workspaceId) =>
      WorkspaceEmblemOfProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'workspaceEmblemOfProvider';
}

/// The active workspace's emblem; null while nothing is loaded.

@ProviderFor(workspaceEmblem)
final workspaceEmblemProvider = WorkspaceEmblemProvider._();

/// The active workspace's emblem; null while nothing is loaded.

final class WorkspaceEmblemProvider
    extends
        $FunctionalProvider<
          AsyncValue<Uint8List?>,
          Uint8List?,
          FutureOr<Uint8List?>
        >
    with $FutureModifier<Uint8List?>, $FutureProvider<Uint8List?> {
  /// The active workspace's emblem; null while nothing is loaded.
  WorkspaceEmblemProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceEmblemProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceEmblemHash();

  @$internal
  @override
  $FutureProviderElement<Uint8List?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Uint8List?> create(Ref ref) {
    return workspaceEmblem(ref);
  }
}

String _$workspaceEmblemHash() => r'01899773edb2765d263a33cc0100951b0b0cf4f1';

/// #1289 — the decision behind choosing an emblem. The re-encode needs
/// the engine, so it is handed in here and `application/` stays pure.

@ProviderFor(emblems)
final emblemsProvider = EmblemsProvider._();

/// #1289 — the decision behind choosing an emblem. The re-encode needs
/// the engine, so it is handed in here and `application/` stays pure.

final class EmblemsProvider
    extends $FunctionalProvider<Emblems, Emblems, Emblems>
    with $Provider<Emblems> {
  /// #1289 — the decision behind choosing an emblem. The re-encode needs
  /// the engine, so it is handed in here and `application/` stays pure.
  EmblemsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'emblemsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$emblemsHash();

  @$internal
  @override
  $ProviderElement<Emblems> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Emblems create(Ref ref) {
    return emblems(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Emblems value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Emblems>(value),
    );
  }
}

String _$emblemsHash() => r'10e3bfbef40c8ee6018446dbb61c415e2109a784';
