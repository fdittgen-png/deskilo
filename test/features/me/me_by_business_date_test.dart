// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me with a test business on a chosen date beside a real one: each answers by its own time.
import 'package:deskilo/core/data/host_business_dates.dart';
import 'package:deskilo/core/data/host_composition.dart';
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/providers/me_snooze_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real moment, and the one the test business stands on: 63 days later.
final _real = DateTime(2026, 12, 29, 10), _there = DateTime(2027, 3, 2, 9);
final _dated = {'test': BusinessMoment(stood: _there, heard: _real)};

/// A booking of a business.
class _Row implements HostRow {
  const _Row(this.id, this.workspaceId, this.startsAt);

  @override
  final String id, workspaceId;
  @override
  final DateTime startsAt;
}

/// A page of bookings.
class _Page implements HostPage<_Row, HostCursor> {
  const _Page(this.items, {this.next});

  @override
  final List<_Row> items;
  @override
  final HostCursor? next;
  @override
  bool get hasMore => next != null;
  @override
  Map<String, String> get zones => const {};
}

/// Where the snoozes are kept in a test.
class _Store implements MeSnoozeStore {
  Map<String, String> kept = {};

  @override
  Future<Map<String, String>> read() async => kept;

  @override
  Future<void> write(Map<String, String> until) async => kept = until;
}

void main() {
  final rows = [
    _Row('real-soon', 'real', _real.add(const Duration(hours: 3))),
    _Row('test-long-over', 'test', _real.add(const Duration(hours: 4))),
    _Row('test-soon', 'test', _there.add(const Duration(hours: 2))),
  ];

  Future<(List<String>, List<HostQuery>)> read(HostQuery query, {Map<String, BusinessMoment>? dated, HostCursor? next}) async {
    final asked = <HostQuery>[];
    final page = await pageByBusinessDates<_Row, _Page>(
      source: const PersonalSource(installationId: 'home', workspaceIds: ['real', 'test'], hostedHere: true),
      query: query, real: FixedClock(_real), dated: dated ?? _dated,
      read: (q) async {
        asked.add(q);
        return _Page([
          for (final r in rows)
            if (!r.startsAt.isBefore(q.from) && r.startsAt.isBefore(q.to) && (q.workspaceId ?? r.workspaceId) == r.workspaceId) r,
        ], next: q.workspaceId == null ? next : null);
      },
      withItems: (page, items) => _Page(items, next: page.next),
    );
    return ([for (final r in page.items) r.id], asked);
  }

  final days = HostQuery(from: DateTime(2026, 12, 29), to: DateTime(2027, 1, 28));

  test('the next days of a test business are those after its chosen date; the real one keeps its own', () async {
    final (ids, asked) = await read(days);
    expect(ids, ['real-soon', 'test-soon']);
    expect(asked.last.from, DateTime(2027, 3, 2));
  });

  test('a person without a chosen date causes the one call of before', () async {
    final (ids, asked) = await read(days, dated: const {});
    expect(ids, ['real-soon', 'test-long-over']);
    expect(asked, [same(days)]);
  });

  test('days a person picked elsewhere in time are taken as they are', () async {
    final (ids, asked) = await read(HostQuery(from: DateTime(2027, 3), to: DateTime(2027, 4)));
    expect(ids, ['test-soon']);
    expect(asked, hasLength(1));
  });

  test('while a page of the others is still to come, the other dates wait for it', () async {
    final (ids, _) = await read(days, next: HostCursor(afterStart: _real, afterId: 'x'));
    expect(ids, ['real-soon']);
  });

  test('a document of a test business put off until tomorrow comes back on the next day there, and when the date goes back', () async {
    final store = _Store();
    var dated = _dated;
    final container = ProviderContainer(overrides: [
      realClockProvider.overrideWithValue(FixedClock(_real)),
      datedBusinessesProvider.overrideWith((ref) => dated),
      meSnoozeStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(container.dispose);
    Future<Iterable<String>> hidden(Map<String, BusinessMoment> now) async {
      dated = now;
      container
        ..invalidate(datedBusinessesProvider)
        ..invalidate(meSnoozeProvider);
      return (await container.read(meSnoozeProvider.future)).keys;
    }

    await container.read(meSnoozeProvider.future);
    await container.read(meSnoozeProvider.notifier).snooze('document|test|1');
    await container.read(meSnoozeProvider.notifier).snooze('document|real|2');
    expect(await hidden(_dated), ['document|test|1', 'document|real|2']);
    expect(await hidden({'test': BusinessMoment(stood: _there.add(const Duration(days: 1)), heard: _real)}), ['document|real|2']);
    expect(await hidden(const {}), ['document|real|2']);
  });
}
