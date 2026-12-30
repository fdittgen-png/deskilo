// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "The next days" and "the days until today" of a person, where some of their businesses stand on a chosen date: such a business
// answers for the days around its own today, every other for the days around the real one.
import '../time/business_day.dart';
import '../time/clock.dart';
import 'host_composition.dart';
import 'host_read.dart';

/// How many pages are read of one business on a chosen date before the rest is left out.
const _pagesOfOne = 10;

/// The day of [instant] on the calendar of [zone], as a day without a zone.
DateTime _dayIn(DateTime instant, String? zone) {
  final at = zone == null ? instant.toLocal() : businessDateOf(instant, zone);
  return DateTime.utc(at.year, at.month, at.day);
}

/// The page of [source] for [query], read with [read]. Where the days asked for contain the real today and nobody asked for one
/// business alone, the rows of the [dated] businesses of this host are read again for the same days around their own today. They come
/// with the last page of the others, so that a page still to come never hides behind their dates. Any other days are taken as asked.
Future<P> pageByBusinessDates<T extends HostRow, P extends HostPage<T, HostCursor>>({
  required PersonalSource source,
  required HostQuery query,
  required Clock real,
  required Map<String, BusinessMoment> dated,
  required Future<P> Function(HostQuery query) read,
  required P Function(P page, List<T> items) withItems,
}) async {
  final here = [
    if (source.hostedHere)
      for (final id in source.workspaceIds)
        if (dated.containsKey(id)) id,
  ];
  final now = real.now();
  if (here.isEmpty || query.workspaceId != null || now.isBefore(query.from) || !now.isBefore(query.to)) return read(query);

  Future<List<T>> around(String id) async {
    final moment = dated[id]!, days = _dayIn(ChosenClock(moment, real).now(), moment.zone).difference(_dayIn(now, moment.zone)).inDays;
    DateTime moved(DateTime at) => DateTime(at.year, at.month, at.day + days, at.hour, at.minute);
    HostQuery? next = HostQuery(from: moved(query.from), to: moved(query.to), workspaceId: id, direction: query.direction);
    final items = <T>[];
    for (var i = 0; next != null && i < _pagesOfOne; i++) {
      final page = await read(next), cursor = page.next;
      items.addAll(page.items);
      next = page.hasMore && cursor != null ? next.continuedAfter(cursor) : null;
    }
    return items;
  }

  final page = await read(query);
  final others = [for (final item in page.items) if (!here.contains(item.workspaceId)) item];
  if (page.hasMore) return withItems(page, others);
  return withItems(page, [...others, for (final items in await Future.wait(here.map(around))) ...items]);
}
