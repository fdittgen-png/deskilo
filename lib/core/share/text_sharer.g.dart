// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'text_sharer.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Shares a text for a page that says what became of it. Where a browser has no share window the answer is
/// [TextShareOutcome.notPossible]: the package would open a mail program instead, which many a computer does not have, and
/// nothing would tell the page.

@ProviderFor(textSharing)
final textSharingProvider = TextSharingProvider._();

/// Shares a text for a page that says what became of it. Where a browser has no share window the answer is
/// [TextShareOutcome.notPossible]: the package would open a mail program instead, which many a computer does not have, and
/// nothing would tell the page.

final class TextSharingProvider
    extends $FunctionalProvider<TextSharing, TextSharing, TextSharing>
    with $Provider<TextSharing> {
  /// Shares a text for a page that says what became of it. Where a browser has no share window the answer is
  /// [TextShareOutcome.notPossible]: the package would open a mail program instead, which many a computer does not have, and
  /// nothing would tell the page.
  TextSharingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'textSharingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$textSharingHash();

  @$internal
  @override
  $ProviderElement<TextSharing> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  TextSharing create(Ref ref) {
    return textSharing(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TextSharing value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TextSharing>(value),
    );
  }
}

String _$textSharingHash() => r'15158c65373fbd149a627cb0e6effba2825ee96a';

/// Injectable seam over `share_plus` text sharing so widget tests can
/// capture the exact message the app would share — the text twin of
/// [linkLauncherProvider] and [fileSaverProvider]. It does not say what
/// became of the text: a page that tells the person uses [textSharing].

@ProviderFor(textSharer)
final textSharerProvider = TextSharerProvider._();

/// Injectable seam over `share_plus` text sharing so widget tests can
/// capture the exact message the app would share — the text twin of
/// [linkLauncherProvider] and [fileSaverProvider]. It does not say what
/// became of the text: a page that tells the person uses [textSharing].

final class TextSharerProvider
    extends $FunctionalProvider<TextSharer, TextSharer, TextSharer>
    with $Provider<TextSharer> {
  /// Injectable seam over `share_plus` text sharing so widget tests can
  /// capture the exact message the app would share — the text twin of
  /// [linkLauncherProvider] and [fileSaverProvider]. It does not say what
  /// became of the text: a page that tells the person uses [textSharing].
  TextSharerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'textSharerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$textSharerHash();

  @$internal
  @override
  $ProviderElement<TextSharer> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  TextSharer create(Ref ref) {
    return textSharer(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TextSharer value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TextSharer>(value),
    );
  }
}

String _$textSharerHash() => r'c960891f74ae2fe05f2c230c6ad681a7d899e061';
