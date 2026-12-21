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

String _$attentionHash() => r'e3a061c363aa52fa38ed413fe36c669df8624fc1';

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - reads once more when it is invalidated: by the realtime changes that
///   invalidate the list, or when the features or permissions that decide
///   which sources open change.
/// Between those, it keeps its last value.

@ProviderFor(AttentionMenuCount)
final attentionMenuCountProvider = AttentionMenuCountProvider._();

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - reads once more when it is invalidated: by the realtime changes that
///   invalidate the list, or when the features or permissions that decide
///   which sources open change.
/// Between those, it keeps its last value.
final class AttentionMenuCountProvider
    extends $NotifierProvider<AttentionMenuCount, int> {
  /// The number on the menu entry of What needs you: the lines of work the
  /// list has, the number its page's summary says.
  ///
  /// It is the one shared source of that number, and it does not keep the
  /// list live. The list watches every source's reads, so a page that keeps it
  /// reads all the sources again on each change of the open business; the menu
  /// is on every page, and with it every save would. Instead the count:
  /// - reads the list once when it starts, for each business, and lets it go;
  /// - takes each new answer of the list while a page (the Overview,
  ///   What needs you) keeps the list live anyway, at no cost;
  /// - reads once more when it is invalidated: by the realtime changes that
  ///   invalidate the list, or when the features or permissions that decide
  ///   which sources open change.
  /// Between those, it keeps its last value.
  AttentionMenuCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attentionMenuCountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attentionMenuCountHash();

  @$internal
  @override
  AttentionMenuCount create() => AttentionMenuCount();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$attentionMenuCountHash() =>
    r'c77cc1ce78f3308ccb855f1325ebee67e3e06342';

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - reads once more when it is invalidated: by the realtime changes that
///   invalidate the list, or when the features or permissions that decide
///   which sources open change.
/// Between those, it keeps its last value.

abstract class _$AttentionMenuCount extends $Notifier<int> {
  int build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<int, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<int, int>,
              int,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
