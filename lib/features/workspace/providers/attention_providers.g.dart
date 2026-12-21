// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attention_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Everything waiting on this person, in the order they should meet it.
///
/// Read by the attention screen and the Overview. Every source the person
/// may see is asked at once; a source that fails gives one row naming it
/// instead of its lines, so the list is never blanked by one part and an
/// empty answer means every part answered "nothing".

@ProviderFor(attention)
final attentionProvider = AttentionProvider._();

/// Everything waiting on this person, in the order they should meet it.
///
/// Read by the attention screen and the Overview. Every source the person
/// may see is asked at once; a source that fails gives one row naming it
/// instead of its lines, so the list is never blanked by one part and an
/// empty answer means every part answered "nothing".

final class AttentionProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Attention>>,
          List<Attention>,
          FutureOr<List<Attention>>
        >
    with $FutureModifier<List<Attention>>, $FutureProvider<List<Attention>> {
  /// Everything waiting on this person, in the order they should meet it.
  ///
  /// Read by the attention screen and the Overview. Every source the person
  /// may see is asked at once; a source that fails gives one row naming it
  /// instead of its lines, so the list is never blanked by one part and an
  /// empty answer means every part answered "nothing".
  AttentionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attentionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attentionHash();

  @$internal
  @override
  $FutureProviderElement<List<Attention>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Attention>> create(Ref ref) {
    return attention(ref);
  }
}

String _$attentionHash() => r'bf053ee8280adcece5e678f0ce369c52c0202d9e';
