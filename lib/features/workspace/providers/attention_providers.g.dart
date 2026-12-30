// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attention_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Everything waiting on this person, in the order they should meet it. The page's own reads go out before it asks.
///
/// Read by the attention screen and the Overview. Every source the person
/// may see is asked at once; a source that fails gives one row naming it
/// instead of its lines, so the list is never blanked by one part and an
/// empty answer means every part answered "nothing".

@ProviderFor(attention)
final attentionProvider = AttentionProvider._();

/// Everything waiting on this person, in the order they should meet it. The page's own reads go out before it asks.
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
  /// Everything waiting on this person, in the order they should meet it. The page's own reads go out before it asks.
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

String _$attentionHash() => r'd3d6d86eb9393dacbd8d60fca41c77d10c29d24c';

/// What a page shows of [attentionProvider]: its answer, except while another
/// business has just been opened or another account has signed in.
///
/// The list keeps its last lines while it is read again, which is right for
/// the same business and wrong for another one: the names and the amounts of
/// the business before would stand under the new one's name, and what one person
/// may see before the next. So from a change of business or of account until the
/// list answers, the pages have no line to show.

@ProviderFor(ShownAttention)
final shownAttentionProvider = ShownAttentionProvider._();

/// What a page shows of [attentionProvider]: its answer, except while another
/// business has just been opened or another account has signed in.
///
/// The list keeps its last lines while it is read again, which is right for
/// the same business and wrong for another one: the names and the amounts of
/// the business before would stand under the new one's name, and what one person
/// may see before the next. So from a change of business or of account until the
/// list answers, the pages have no line to show.
final class ShownAttentionProvider
    extends $NotifierProvider<ShownAttention, AsyncValue<List<Attention>>> {
  /// What a page shows of [attentionProvider]: its answer, except while another
  /// business has just been opened or another account has signed in.
  ///
  /// The list keeps its last lines while it is read again, which is right for
  /// the same business and wrong for another one: the names and the amounts of
  /// the business before would stand under the new one's name, and what one person
  /// may see before the next. So from a change of business or of account until the
  /// list answers, the pages have no line to show.
  ShownAttentionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'shownAttentionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$shownAttentionHash();

  @$internal
  @override
  ShownAttention create() => ShownAttention();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<Attention>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<List<Attention>>>(value),
    );
  }
}

String _$shownAttentionHash() => r'13701e6bf24a2dbfd32fd81b308132c05cc0122e';

/// What a page shows of [attentionProvider]: its answer, except while another
/// business has just been opened or another account has signed in.
///
/// The list keeps its last lines while it is read again, which is right for
/// the same business and wrong for another one: the names and the amounts of
/// the business before would stand under the new one's name, and what one person
/// may see before the next. So from a change of business or of account until the
/// list answers, the pages have no line to show.

abstract class _$ShownAttention extends $Notifier<AsyncValue<List<Attention>>> {
  AsyncValue<List<Attention>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<List<Attention>>, AsyncValue<List<Attention>>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<List<Attention>>,
                AsyncValue<List<Attention>>
              >,
              AsyncValue<List<Attention>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go,
///   keeping what each source answered;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - after a change, reads only the sources the change touched, once
///   [menuCountQuiet] has passed without another and never twice within
///   [menuCountRest]; every [menuCountUnheard] such a reading takes along the
///   sources that no change reports on;
/// - starts over, at once, when the business, the account, the features or
///   the permissions that decide which sources open change.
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
/// - reads the list once when it starts, for each business, and lets it go,
///   keeping what each source answered;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - after a change, reads only the sources the change touched, once
///   [menuCountQuiet] has passed without another and never twice within
///   [menuCountRest]; every [menuCountUnheard] such a reading takes along the
///   sources that no change reports on;
/// - starts over, at once, when the business, the account, the features or
///   the permissions that decide which sources open change.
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
  /// - reads the list once when it starts, for each business, and lets it go,
  ///   keeping what each source answered;
  /// - takes each new answer of the list while a page (the Overview,
  ///   What needs you) keeps the list live anyway, at no cost;
  /// - after a change, reads only the sources the change touched, once
  ///   [menuCountQuiet] has passed without another and never twice within
  ///   [menuCountRest]; every [menuCountUnheard] such a reading takes along the
  ///   sources that no change reports on;
  /// - starts over, at once, when the business, the account, the features or
  ///   the permissions that decide which sources open change.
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
    r'e74dc1da2905d61b65c77b82024cbce35c8fc60c';

/// The number on the menu entry of What needs you: the lines of work the
/// list has, the number its page's summary says.
///
/// It is the one shared source of that number, and it does not keep the
/// list live. The list watches every source's reads, so a page that keeps it
/// reads all the sources again on each change of the open business; the menu
/// is on every page, and with it every save would. Instead the count:
/// - reads the list once when it starts, for each business, and lets it go,
///   keeping what each source answered;
/// - takes each new answer of the list while a page (the Overview,
///   What needs you) keeps the list live anyway, at no cost;
/// - after a change, reads only the sources the change touched, once
///   [menuCountQuiet] has passed without another and never twice within
///   [menuCountRest]; every [menuCountUnheard] such a reading takes along the
///   sources that no change reports on;
/// - starts over, at once, when the business, the account, the features or
///   the permissions that decide which sources open change.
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
