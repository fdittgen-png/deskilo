// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'usage_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #2590 — one month of usage as a PURE read, with how complete it is: it
/// records nothing, and a month nobody has recorded reads as incomplete.
/// #5161 — it names no member: the server answers what the reader may see,
/// and narrowing to one person (#833) is not offered.

@ProviderFor(usageRead)
final usageReadProvider = UsageReadFamily._();

/// #2590 — one month of usage as a PURE read, with how complete it is: it
/// records nothing, and a month nobody has recorded reads as incomplete.
/// #5161 — it names no member: the server answers what the reader may see,
/// and narrowing to one person (#833) is not offered.

final class UsageReadProvider
    extends
        $FunctionalProvider<
          AsyncValue<UsageRead>,
          UsageRead,
          FutureOr<UsageRead>
        >
    with $FutureModifier<UsageRead>, $FutureProvider<UsageRead> {
  /// #2590 — one month of usage as a PURE read, with how complete it is: it
  /// records nothing, and a month nobody has recorded reads as incomplete.
  /// #5161 — it names no member: the server answers what the reader may see,
  /// and narrowing to one person (#833) is not offered.
  UsageReadProvider._({
    required UsageReadFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'usageReadProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$usageReadHash();

  @override
  String toString() {
    return r'usageReadProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<UsageRead> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<UsageRead> create(Ref ref) {
    final argument = this.argument as String;
    return usageRead(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is UsageReadProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$usageReadHash() => r'083d62c3bda6b263e7a4d226c719c90fde5ca373';

/// #2590 — one month of usage as a PURE read, with how complete it is: it
/// records nothing, and a month nobody has recorded reads as incomplete.
/// #5161 — it names no member: the server answers what the reader may see,
/// and narrowing to one person (#833) is not offered.

final class UsageReadFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<UsageRead>, String> {
  UsageReadFamily._()
    : super(
        retry: null,
        name: r'usageReadProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #2590 — one month of usage as a PURE read, with how complete it is: it
  /// records nothing, and a month nobody has recorded reads as incomplete.
  /// #5161 — it names no member: the server answers what the reader may see,
  /// and narrowing to one person (#833) is not offered.

  UsageReadProvider call(String period) =>
      UsageReadProvider._(argument: period, from: this);

  @override
  String toString() => r'usageReadProvider';
}
