// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'language_words.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The words of [language], fetched when they are not in memory; there at once when they are.

@ProviderFor(languageWords)
final languageWordsProvider = LanguageWordsFamily._();

/// The words of [language], fetched when they are not in memory; there at once when they are.

final class LanguageWordsProvider
    extends
        $FunctionalProvider<
          AsyncValue<AppLocalizations>,
          AppLocalizations,
          FutureOr<AppLocalizations>
        >
    with $FutureModifier<AppLocalizations>, $FutureProvider<AppLocalizations> {
  /// The words of [language], fetched when they are not in memory; there at once when they are.
  LanguageWordsProvider._({
    required LanguageWordsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'languageWordsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$languageWordsHash();

  @override
  String toString() {
    return r'languageWordsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<AppLocalizations> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<AppLocalizations> create(Ref ref) {
    final argument = this.argument as String;
    return languageWords(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is LanguageWordsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$languageWordsHash() => r'be5d7ced23d2d915f6ad265896f333699b67923f';

/// The words of [language], fetched when they are not in memory; there at once when they are.

final class LanguageWordsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<AppLocalizations>, String> {
  LanguageWordsFamily._()
    : super(
        retry: null,
        name: r'languageWordsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The words of [language], fetched when they are not in memory; there at once when they are.

  LanguageWordsProvider call(String language) =>
      LanguageWordsProvider._(argument: language, from: this);

  @override
  String toString() => r'languageWordsProvider';
}

/// The words of every language of the app: for a page that finds a stored text again whatever language it was written in,
/// or that works in all of them.

@ProviderFor(everyLanguageWords)
final everyLanguageWordsProvider = EveryLanguageWordsProvider._();

/// The words of every language of the app: for a page that finds a stored text again whatever language it was written in,
/// or that works in all of them.

final class EveryLanguageWordsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AppLocalizations>>,
          List<AppLocalizations>,
          FutureOr<List<AppLocalizations>>
        >
    with
        $FutureModifier<List<AppLocalizations>>,
        $FutureProvider<List<AppLocalizations>> {
  /// The words of every language of the app: for a page that finds a stored text again whatever language it was written in,
  /// or that works in all of them.
  EveryLanguageWordsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'everyLanguageWordsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$everyLanguageWordsHash();

  @$internal
  @override
  $FutureProviderElement<List<AppLocalizations>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<AppLocalizations>> create(Ref ref) {
    return everyLanguageWords(ref);
  }
}

String _$everyLanguageWordsHash() =>
    r'7d6696f32bc9b6e40eac32a9ecaa6a6923599d29';
