// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 1 -- what a person's list read from every host their account names is made of, whatever its rows are
// (#2553 C2-C4, first written for My reservations; a studio's sessions compose the same way). Each host is a slot with
// its own state (reading, read, failed); one that fails or cannot be reached never hides the others. The pages of all
// slots merge by start time, and a row is shown only up to the horizon: the last row of every slot that still has more,
// so a later page of a slower host can never land above what is already on screen. A host read again keeps what it
// showed, marked stale, through an outage; a refusal that withdraws it purges it. Pure Dart.
import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;

import '../i18n/time_zones.dart';

/// A row a host answers: what it is, in which business, and when it starts.
abstract interface class HostRow {
  String get id;
  String get workspaceId;
  DateTime get startsAt;
}

/// A host asked: its installation and the businesses of it the account names.
abstract interface class HostSource {
  String get installationId;
  List<String> get workspaceIds;
}

/// One page a host answered: its rows, where the next starts ([C]), and the zones of its businesses.
abstract interface class HostPage<T extends HostRow, C> {
  List<T> get items;
  C? get next;
  bool get hasMore;
  Map<String, String> get zones;
}

/// A failure that withdraws what a host showed before (it refused me, it cannot be reached with its own verified
/// client, nobody is signed in), as opposed to an outage, after which what was read stays, stale.
abstract interface class HostWithdrawal {
  bool get withdraws;
}

/// Where one host's read stands.
enum HostSlotState { reading, read, failed }

/// The direction a period is walked: the merge, the horizon and the pages all follow it; [wire] is how a host read
/// names it.
enum HostDirection {
  ascending('asc'),
  descending('desc');

  const HostDirection(this.wire);
  final String wire;
}

/// One host's part of the composition: its pages so far, where the next one starts, and why the last read did not
/// come.
@immutable
class HostSlot<S extends HostSource, T extends HostRow, C> {
  const HostSlot._({
    required this.source,
    required this.state,
    this.items = const [],
    this.next,
    this.hasMore = false,
    this.zones = const {},
    this.loadingMore = false,
    this.failure,
    this.stale = false,
  });

  /// The first page of [source] is being read.
  const HostSlot.reading(S source) : this._(source: source, state: HostSlotState.reading);

  /// The first page of [source] did not come: [failure] says why.
  const HostSlot.failed(S source, Object failure)
    : this._(source: source, state: HostSlotState.failed, failure: failure);

  /// [prior]'s host read again: what it showed stays, marked stale, until the host answers; a plain first read when
  /// it showed nothing.
  factory HostSlot.refreshing(HostSlot<S, T, C> prior) => prior.items.isEmpty
      ? HostSlot.reading(prior.source)
      : HostSlot._(
          source: prior.source,
          state: HostSlotState.reading,
          items: prior.items,
          next: prior.next,
          hasMore: prior.hasMore,
          zones: prior.zones,
          stale: true,
        );

  /// The first page of [source].
  factory HostSlot.firstPage(S source, HostPage<T, C> page) => HostSlot._(
    source: source,
    state: HostSlotState.read,
    items: page.items,
    next: page.next,
    hasMore: page.hasMore,
    zones: page.zones,
  );

  final S source;
  final HostSlotState state;
  final List<T> items;
  final C? next;
  final bool hasMore;
  final Map<String, String> zones;
  final bool loadingMore;

  /// For a failed slot, why its first page did not come; for a read one, why its last further page did not (its
  /// pages stay).
  final Object? failure;

  /// [items] are what the host answered before, kept through an outage while it is read again or does not answer.
  final bool stale;

  String get installationId => source.installationId;

  /// This slot's rows for the host as [source] names it now, read again: a business no longer named loses its rows.
  HostSlot<S, T, C> carriedTo(S source) {
    final kept = [
      for (final i in items)
        if (source.workspaceIds.contains(i.workspaceId)) i,
    ];
    final whole = kept.length == items.length;
    return HostSlot.refreshing(
      HostSlot._(
        source: source,
        state: state,
        items: List.unmodifiable(kept),
        next: whole ? next : null,
        hasMore: whole && hasMore,
        zones: zones,
      ),
    );
  }

  /// The host did not answer the read again: what it showed stays, stale, beside [error].
  HostSlot<S, T, C> outage(Object error) => HostSlot._(
    source: source,
    state: HostSlotState.failed,
    items: items,
    next: next,
    hasMore: hasMore,
    zones: zones,
    failure: error,
    stale: true,
  );

  /// The next page is being read.
  HostSlot<S, T, C> get readingMore => HostSlot._(
    source: source,
    state: state,
    items: items,
    next: next,
    hasMore: hasMore,
    zones: zones,
    loadingMore: true,
  );

  /// [page] appended after the pages so far.
  HostSlot<S, T, C> appended(HostPage<T, C> page) => HostSlot._(
    source: source,
    state: HostSlotState.read,
    items: List.unmodifiable([...items, ...page.items]),
    next: page.next,
    hasMore: page.hasMore,
    zones: Map.unmodifiable({...zones, ...page.zones}),
  );

  /// The further page did not come; the pages so far stay.
  HostSlot<S, T, C> moreFailed(Object error) => HostSlot._(
    source: source,
    state: state,
    items: items,
    next: next,
    hasMore: hasMore,
    zones: zones,
    failure: error,
  );

  /// The row [id] as [item] now; removed when [item] is null (its host no longer lists it for me).
  HostSlot<S, T, C> withItem(String id, T? item) => HostSlot._(
    source: source,
    state: state,
    items: List.unmodifiable([
      for (final i in items)
        if (i.id != id) i else ?item,
    ]),
    next: next,
    hasMore: hasMore,
    zones: zones,
    loadingMore: loadingMore,
    failure: failure,
    stale: stale,
  );
}

/// One row in the composed list, with the host it came from and the zone of its business.
@immutable
class HostEntry<T extends HostRow> {
  const HostEntry({required this.item, required this.source, this.zone});

  final T item;

  /// The installation the row was read from.
  final String source;

  /// The IANA zone of the row's business; null when its host named none.
  final String? zone;

  /// The calendar day the row starts on in its business's own zone; on the device's calendar only when the host named
  /// no known zone.
  DateTime get day {
    final local = wall(item.startsAt);
    return DateTime(local.year, local.month, local.day);
  }

  /// [instant] on the wall clock of the row's business; the device's when its host named no known zone.
  DateTime wall(DateTime instant) {
    final name = zone;
    if (name != null && TimeZones.isKnown(name)) {
      return tz.TZDateTime.from(instant, tz.getLocation(name));
    }
    return instant.toLocal();
  }

  /// The business's zone when its wall clock differs from the device's at the row's start; null when they agree or
  /// none is known. A card then names the zone its times are in.
  String? get foreignZone {
    final name = zone;
    if (name == null || !TimeZones.isKnown(name)) return null;
    final there = tz.TZDateTime.from(item.startsAt, tz.getLocation(name));
    return there.timeZoneOffset == item.startsAt.toLocal().timeZoneOffset ? null : name;
  }
}

/// (start, host, id): the order of the composed list, total and stable.
int _order(HostEntry a, HostEntry b) {
  final byStart = a.item.startsAt.compareTo(b.item.startsAt);
  if (byStart != 0) return byStart;
  final bySource = a.source.compareTo(b.source);
  return bySource != 0 ? bySource : a.item.id.compareTo(b.item.id);
}

/// Every host's slot, in the order the sources were named.
@immutable
class HostComposition<S extends HostSource, T extends HostRow, C> {
  HostComposition(this.slots, {this.direction = HostDirection.ascending, this.principal});

  final List<HostSlot<S, T, C>> slots;

  /// The account the composition was read for: shown only to it, carried into a read again only for it.
  final String? principal;

  /// The way the period is walked: the merge, the horizon and the pages all follow it.
  final HostDirection direction;

  int _ordered(HostEntry<T> a, HostEntry<T> b) => direction == HostDirection.ascending ? _order(a, b) : _order(b, a);

  /// [slot] in place of the one of the same host.
  HostComposition<S, T, C> replacing(HostSlot<S, T, C> slot) => HostComposition(
    List.unmodifiable(slots.map((s) => s.installationId == slot.installationId ? slot : s)),
    direction: direction,
    principal: principal,
  );

  /// The row [id] of host [installationId] as [item] now, or removed when [item] is null.
  HostComposition<S, T, C> withItem(String installationId, String id, T? item) {
    final slot = slotOf(installationId);
    return slot == null ? this : replacing(slot.withItem(id, item));
  }

  /// [source]'s answer placed in its slot: its first [page] (or the [failure] of it) when [first], else a further page
  /// appended (or its failure beside the pages so far). A host no slot names is ignored.
  HostComposition<S, T, C> answered(S source, {required bool first, HostPage<T, C>? page, Object? failure}) {
    final slot = slotOf(source.installationId);
    if (slot == null) return this;
    final error = failure ?? StateError('no page and no failure');
    final revoked = error is HostWithdrawal && error.withdraws;
    final HostSlot<S, T, C> answer;
    if (page != null) {
      answer = first ? HostSlot.firstPage(source, page) : slot.appended(page);
    } else if (revoked || (first && slot.items.isEmpty)) {
      answer = HostSlot.failed(source, error);
    } else {
      answer = first ? slot.outage(error) : slot.moreFailed(error);
    }
    return replacing(answer);
  }

  /// Every read host that has a further page, marked as reading it, and where each one continues; only host [only]
  /// when it is given.
  (HostComposition<S, T, C>, List<(S, C)>) askingMore({String? only}) {
    var next = this;
    final asks = <(S, C)>[];
    for (final slot in slots) {
      final cursor = slot.next;
      if ((only != null && slot.installationId != only) ||
          slot.state != HostSlotState.read ||
          !slot.hasMore ||
          slot.loadingMore ||
          cursor == null) {
        continue;
      }
      next = next.replacing(slot.readingMore);
      asks.add((slot.source, cursor));
    }
    return (next, asks);
  }

  HostSlot<S, T, C>? slotOf(String installationId) {
    for (final s in slots) {
      if (s.installationId == installationId) return s;
    }
    return null;
  }

  /// The merged rows that can be shown now: every read slot's items, and a stale slot's, up to the horizon, the
  /// smallest last row of a slot that has more.
  late final List<HostEntry<T>> visible = _visible();

  List<HostEntry<T>> _visible() {
    final all = <HostEntry<T>>[];
    HostEntry<T>? horizon;
    for (final s in slots) {
      if (s.state != HostSlotState.read && !s.stale) continue;
      for (final item in s.items) {
        all.add(HostEntry(item: item, source: s.installationId, zone: s.zones[item.workspaceId]));
      }
      if (s.hasMore && s.items.isNotEmpty) {
        final last = HostEntry(item: s.items.last, source: s.installationId);
        if (horizon == null || _ordered(last, horizon) < 0) horizon = last;
      }
    }
    all.sort(_ordered);
    final h = horizon;
    if (h == null) return List.unmodifiable(all);
    return List.unmodifiable(all.where((e) => _ordered(e, h) <= 0));
  }

  /// A host still has a further page.
  bool get hasMore => slots.any((s) => s.state == HostSlotState.read && s.hasMore);

  bool get loadingMore => slots.any((s) => s.loadingMore);

  /// A host's first page is still being read.
  bool get reading => slots.any((s) => s.state == HostSlotState.reading);

  /// The hosts whose first page did not come.
  List<HostSlot<S, T, C>> get failed => [
    for (final s in slots)
      if (s.state == HostSlotState.failed) s,
  ];

  /// Every host answered, all of its pages are read and none holds a row of the period: only then is the period
  /// empty.
  bool get empty => slots.every((s) => s.state == HostSlotState.read && !s.hasMore) && visible.isEmpty;
}
