// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'event_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(eventRepository)
final eventRepositoryProvider = EventRepositoryProvider._();

final class EventRepositoryProvider
    extends
        $FunctionalProvider<EventRepository, EventRepository, EventRepository>
    with $Provider<EventRepository> {
  EventRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eventRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eventRepositoryHash();

  @$internal
  @override
  $ProviderElement<EventRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  EventRepository create(Ref ref) {
    return eventRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EventRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EventRepository>(value),
    );
  }
}

String _$eventRepositoryHash() => r'55176918c93ae225cdc7ff1ea524f5c2aec7b723';

/// The active workspace's event feed, newest first (server-scoped by role).

@ProviderFor(events)
final eventsProvider = EventsProvider._();

/// The active workspace's event feed, newest first (server-scoped by role).

final class EventsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceEvent>>,
          List<WorkspaceEvent>,
          FutureOr<List<WorkspaceEvent>>
        >
    with
        $FutureModifier<List<WorkspaceEvent>>,
        $FutureProvider<List<WorkspaceEvent>> {
  /// The active workspace's event feed, newest first (server-scoped by role).
  EventsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eventsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eventsHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceEvent>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceEvent>> create(Ref ref) {
    return events(ref);
  }
}

String _$eventsHash() => r'a81f417c449b3ccf0a9c0398ce678c007dbfe7e9';

/// Per-validator audit trail for the visible feed, keyed by event id
/// (#130). Derived from [events], so invalidating the feed refreshes it.

@ProviderFor(eventDecisions)
final eventDecisionsProvider = EventDecisionsProvider._();

/// Per-validator audit trail for the visible feed, keyed by event id
/// (#130). Derived from [events], so invalidating the feed refreshes it.

final class EventDecisionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, List<EventDecision>>>,
          Map<String, List<EventDecision>>,
          FutureOr<Map<String, List<EventDecision>>>
        >
    with
        $FutureModifier<Map<String, List<EventDecision>>>,
        $FutureProvider<Map<String, List<EventDecision>>> {
  /// Per-validator audit trail for the visible feed, keyed by event id
  /// (#130). Derived from [events], so invalidating the feed refreshes it.
  EventDecisionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eventDecisionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eventDecisionsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, List<EventDecision>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, List<EventDecision>>> create(Ref ref) {
    return eventDecisions(ref);
  }
}

String _$eventDecisionsHash() => r'c4e320690d8a57c1484cc3b5b1bc51f2d8be5747';

/// #841 — the ordered decision trail of ONE event, by id, for the
/// document that raised it. The feed only carries the newest hundred
/// events, so an invoice released last quarter is not in it; this reads
/// the event and its decisions directly instead.

@ProviderFor(eventTrail)
final eventTrailProvider = EventTrailFamily._();

/// #841 — the ordered decision trail of ONE event, by id, for the
/// document that raised it. The feed only carries the newest hundred
/// events, so an invoice released last quarter is not in it; this reads
/// the event and its decisions directly instead.

final class EventTrailProvider
    extends
        $FunctionalProvider<
          AsyncValue<EventTrail>,
          EventTrail,
          FutureOr<EventTrail>
        >
    with $FutureModifier<EventTrail>, $FutureProvider<EventTrail> {
  /// #841 — the ordered decision trail of ONE event, by id, for the
  /// document that raised it. The feed only carries the newest hundred
  /// events, so an invoice released last quarter is not in it; this reads
  /// the event and its decisions directly instead.
  EventTrailProvider._({
    required EventTrailFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'eventTrailProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$eventTrailHash();

  @override
  String toString() {
    return r'eventTrailProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<EventTrail> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<EventTrail> create(Ref ref) {
    final argument = this.argument as String;
    return eventTrail(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is EventTrailProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$eventTrailHash() => r'07da7cc500016dae45695967c9875737fa47ca94';

/// #841 — the ordered decision trail of ONE event, by id, for the
/// document that raised it. The feed only carries the newest hundred
/// events, so an invoice released last quarter is not in it; this reads
/// the event and its decisions directly instead.

final class EventTrailFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<EventTrail>, String> {
  EventTrailFamily._()
    : super(
        retry: null,
        name: r'eventTrailProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #841 — the ordered decision trail of ONE event, by id, for the
  /// document that raised it. The feed only carries the newest hundred
  /// events, so an invoice released last quarter is not in it; this reads
  /// the event and its decisions directly instead.

  EventTrailProvider call(String eventId) =>
      EventTrailProvider._(argument: eventId, from: this);

  @override
  String toString() => r'eventTrailProvider';
}

/// The workspace's quorum rules (#130); empty = pre-quorum behavior.

@ProviderFor(validationPolicies)
final validationPoliciesProvider = ValidationPoliciesProvider._();

/// The workspace's quorum rules (#130); empty = pre-quorum behavior.

final class ValidationPoliciesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ValidationPolicy>>,
          List<ValidationPolicy>,
          FutureOr<List<ValidationPolicy>>
        >
    with
        $FutureModifier<List<ValidationPolicy>>,
        $FutureProvider<List<ValidationPolicy>> {
  /// The workspace's quorum rules (#130); empty = pre-quorum behavior.
  ValidationPoliciesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'validationPoliciesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$validationPoliciesHash();

  @$internal
  @override
  $FutureProviderElement<List<ValidationPolicy>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ValidationPolicy>> create(Ref ref) {
    return validationPolicies(ref);
  }
}

String _$validationPoliciesHash() =>
    r'efc30b67f3c9f6a18424cb234d373acb53630990';

/// The pending events awaiting MY decision — the bell badge, the
/// app-icon badge and the notification mirror (#432) all derive from
/// this one list. Same decider rule as the pending cards (#107, #130).

@ProviderFor(myPendingEvents)
final myPendingEventsProvider = MyPendingEventsProvider._();

/// The pending events awaiting MY decision — the bell badge, the
/// app-icon badge and the notification mirror (#432) all derive from
/// this one list. Same decider rule as the pending cards (#107, #130).

final class MyPendingEventsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WorkspaceEvent>>,
          List<WorkspaceEvent>,
          FutureOr<List<WorkspaceEvent>>
        >
    with
        $FutureModifier<List<WorkspaceEvent>>,
        $FutureProvider<List<WorkspaceEvent>> {
  /// The pending events awaiting MY decision — the bell badge, the
  /// app-icon badge and the notification mirror (#432) all derive from
  /// this one list. Same decider rule as the pending cards (#107, #130).
  MyPendingEventsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myPendingEventsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myPendingEventsHash();

  @$internal
  @override
  $FutureProviderElement<List<WorkspaceEvent>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WorkspaceEvent>> create(Ref ref) {
    return myPendingEvents(ref);
  }
}

String _$myPendingEventsHash() => r'4728ab13734b746404c444e327955c97bc289ed7';

/// For whom each waiting request of the feed waits, and which ones only whoever asked can decide. The server is asked
/// only while something waits.

@ProviderFor(decisionOverview)
final decisionOverviewProvider = DecisionOverviewProvider._();

/// For whom each waiting request of the feed waits, and which ones only whoever asked can decide. The server is asked
/// only while something waits.

final class DecisionOverviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<DecisionOverview>,
          DecisionOverview,
          FutureOr<DecisionOverview>
        >
    with $FutureModifier<DecisionOverview>, $FutureProvider<DecisionOverview> {
  /// For whom each waiting request of the feed waits, and which ones only whoever asked can decide. The server is asked
  /// only while something waits.
  DecisionOverviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'decisionOverviewProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$decisionOverviewHash();

  @$internal
  @override
  $FutureProviderElement<DecisionOverview> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<DecisionOverview> create(Ref ref) {
    return decisionOverview(ref);
  }
}

String _$decisionOverviewHash() => r'5304a12baf03e3d21a1aa82a3af5229900a3d50a';

/// How many pending events await MY decision — drives the Events tab
/// badge.

@ProviderFor(myPendingEventCount)
final myPendingEventCountProvider = MyPendingEventCountProvider._();

/// How many pending events await MY decision — drives the Events tab
/// badge.

final class MyPendingEventCountProvider
    extends $FunctionalProvider<AsyncValue<int>, int, FutureOr<int>>
    with $FutureModifier<int>, $FutureProvider<int> {
  /// How many pending events await MY decision — drives the Events tab
  /// badge.
  MyPendingEventCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myPendingEventCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myPendingEventCountHash();

  @$internal
  @override
  $FutureProviderElement<int> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<int> create(Ref ref) {
    return myPendingEventCount(ref);
  }
}

String _$myPendingEventCountHash() =>
    r'542783ac198c924bb32abe39be24a4a26468f5f3';
