// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_notes_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Notes visible to me in the active workspace (#456), newest first —
/// the shell listens and surfaces arrivals as local notifications.

@ProviderFor(myNotes)
final myNotesProvider = MyNotesProvider._();

/// Notes visible to me in the active workspace (#456), newest first —
/// the shell listens and surfaces arrivals as local notifications.

final class MyNotesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<MemberNote>>,
          List<MemberNote>,
          FutureOr<List<MemberNote>>
        >
    with $FutureModifier<List<MemberNote>>, $FutureProvider<List<MemberNote>> {
  /// Notes visible to me in the active workspace (#456), newest first —
  /// the shell listens and surfaces arrivals as local notifications.
  MyNotesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myNotesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myNotesHash();

  @$internal
  @override
  $FutureProviderElement<List<MemberNote>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<MemberNote>> create(Ref ref) {
    return myNotes(ref);
  }
}

String _$myNotesHash() => r'8ca767ec88da938ddc1c772f4a76256eb64c3ccd';

/// The ids of my UNREAD received notes (#539): a direct note is unread
/// until its read receipt lands (0105 — stamped when its CONVERSATION
/// opens, 0108); a broadcast has no per-reader server state, so it
/// counts until the Events screen has been opened (the device stamp).
/// Rows bold on it, the bell counts it, the Unread filter shows it.

@ProviderFor(unreadNoteIds)
final unreadNoteIdsProvider = UnreadNoteIdsProvider._();

/// The ids of my UNREAD received notes (#539): a direct note is unread
/// until its read receipt lands (0105 — stamped when its CONVERSATION
/// opens, 0108); a broadcast has no per-reader server state, so it
/// counts until the Events screen has been opened (the device stamp).
/// Rows bold on it, the bell counts it, the Unread filter shows it.

final class UnreadNoteIdsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Set<String>>,
          Set<String>,
          FutureOr<Set<String>>
        >
    with $FutureModifier<Set<String>>, $FutureProvider<Set<String>> {
  /// The ids of my UNREAD received notes (#539): a direct note is unread
  /// until its read receipt lands (0105 — stamped when its CONVERSATION
  /// opens, 0108); a broadcast has no per-reader server state, so it
  /// counts until the Events screen has been opened (the device stamp).
  /// Rows bold on it, the bell counts it, the Unread filter shows it.
  UnreadNoteIdsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unreadNoteIdsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unreadNoteIdsHash();

  @$internal
  @override
  $FutureProviderElement<Set<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Set<String>> create(Ref ref) {
    return unreadNoteIds(ref);
  }
}

String _$unreadNoteIdsHash() => r'6edef797a043bcafc79a7a635c8b1695fbca352f';

/// Unread member notes (#464, reworked #539): the bell and the
/// app-icon badge count [unreadNoteIds]. Direct notes clear when their
/// conversation is opened; broadcasts when the Events screen is.

@ProviderFor(UnreadNoteCount)
final unreadNoteCountProvider = UnreadNoteCountProvider._();

/// Unread member notes (#464, reworked #539): the bell and the
/// app-icon badge count [unreadNoteIds]. Direct notes clear when their
/// conversation is opened; broadcasts when the Events screen is.
final class UnreadNoteCountProvider
    extends $AsyncNotifierProvider<UnreadNoteCount, int> {
  /// Unread member notes (#464, reworked #539): the bell and the
  /// app-icon badge count [unreadNoteIds]. Direct notes clear when their
  /// conversation is opened; broadcasts when the Events screen is.
  UnreadNoteCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unreadNoteCountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unreadNoteCountHash();

  @$internal
  @override
  UnreadNoteCount create() => UnreadNoteCount();
}

String _$unreadNoteCountHash() => r'45e5cad597e012586f41558211327f67141b6438';

/// Unread member notes (#464, reworked #539): the bell and the
/// app-icon badge count [unreadNoteIds]. Direct notes clear when their
/// conversation is opened; broadcasts when the Events screen is.

abstract class _$UnreadNoteCount extends $AsyncNotifier<int> {
  FutureOr<int> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<int>, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<int>, int>,
              AsyncValue<int>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
