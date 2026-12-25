// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours given per teacher: added up from the classes held, over every page, and only for whoever may see people at
// the moment the answer arrives.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/bi_class_scope.dart' show BiTeacherName;
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:deskilo/features/workspace/domain/teacher_hours.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/bi_teacher_names.dart';
import 'package:deskilo/features/workspace/providers/session_rows_providers.dart';
import 'package:deskilo/features/workspace/providers/teacher_hours_provider.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A class as the server sends it, given by [teachers], from [start] to [end].
Map<String, Object?> _class(String start, String? end, List<String> teachers, {bool withheld = false}) => {
  'session_id': 'c-$start', 'starts_at': start, 'ends_at': ?end, 'service': 'Yoga', 'room': 'Hall', 'offered': 10,
  'taken': 8, 'came': 8, 'not_come': 0, 'attendance_open': 0, 'late_cancellations': 0, 'waiting': 0,
  'teachers': [for (final t in teachers) {'id': t, 'name': t.toUpperCase()}],
  'teachers_withheld': withheld,
};

/// The classes [rows] as the app reads them.
List<SessionHeldRow> _read(List<Map<String, Object?>> rows) =>
    sessionRowsFromJson({'rows': rows}, fillRateKpiId).rows.cast<SessionHeldRow>();

/// Answers one page after the other, each when the test lets it.
class _Pages implements SessionRowsRepository {
  _Pages(this.pages);

  final List<List<Map<String, Object?>>> pages;
  final asked = <Object?>[];

  /// What the next page waits for; null answers at once.
  Completer<void>? gate;

  @override
  Future<SessionRowsPage> page(String workspaceId, String metricId, {
    required DateTime from, required DateTime to, BiFigureFilter? filter, Object? after,
  }) async {
    asked.add(after);
    await gate?.future;
    final n = (after as int?) ?? 0;
    return SessionRowsPage(rows: _read(pages[n]), next: n + 1 < pages.length ? n + 1 : null, withheld: false);
  }
}

/// What the test changes while an answer is on its way.
final _rights = NotifierProvider<_Now<Set<WorkspacePermission>>, Set<WorkspacePermission>>(
  () => _Now(const {WorkspacePermission.viewPersonalData}),
);
final _name = NotifierProvider<_Now<BiTeacherName?>, BiTeacherName?>(() => _Now(null));
final _open = NotifierProvider<_Now<String>, String>(() => _Now('w'));

/// A value of the test's own.
class _Now<T> extends Notifier<T> {
  _Now(this.first);

  final T first;

  @override
  T build() => first;

  /// Makes [value] the one of now.
  void put(T value) => state = value;
}

const _workspace = Workspace(id: 'w', name: 'W', inviteCode: 'x', countryCode: 'GB', currencyCode: 'GBP', timezone: 'Europe/London');

void main() {
  final asked = teacherHoursProvider((workspaceId: 'w', period: BiPeriod.parse(BiGrain.month, '2026-03')!));

  /// A reader of [pages], whose answer is held as an open page holds it.
  Future<ProviderContainer> reader(_Pages pages) async {
    final c = ProviderContainer(
      overrides: [
        sessionRowsRepositoryProvider.overrideWithValue(pages),
        myPermissionsProvider.overrideWith((ref) => ref.watch(_rights)),
        biTeacherNamesShownProvider.overrideWith((ref, _) async => ref.watch(_name)),
        currentWorkspaceProvider.overrideWith((ref) async => _workspace.copyWith(id: ref.watch(_open))),
      ],
    );
    addTearDown(c.dispose);
    // the business and its features are read before any page of it opens
    c.listen(enabledFeaturesSyncProvider, (_, _) {});
    await pumpEventQueue();
    c.listen(asked, (_, _) {});
    return c;
  }

  test('a class of two counts for both, the withheld stand together, and the names are in order', () {
    final hours = teacherHoursOf(_read([
      _class('2026-03-02T10:00:00Z', '2026-03-02T11:30:00Z', ['zoe', 'ada']),
      _class('2026-03-03T10:00:00Z', '2026-03-03T11:00:00Z', ['zoe'], withheld: true),
      _class('2026-03-04T10:00:00Z', '2026-03-04T10:45:00Z', []),
    ]));
    expect([for (final t in hours.teachers) (t.name, t.minutes)], [('ADA', 90), ('ZOE', 150)]);
    expect((hours.othersMinutes, hours.nobodyMinutes, hours.shared), (60, 45, true));
  });

  test('a class over the change of the clock counts the minutes it took', () {
    // 00:30 to 02:30 on the wall of London in the night the clock goes forward: one hour
    final hours = teacherHoursOf(_read([_class('2026-03-29T00:30:00+00:00', '2026-03-29T02:30:00+01:00', ['ada'])]));
    expect(hours.teachers.single.minutes, 60);
  });

  test('a class without an end, or with one before its start, gives no hours at all', () {
    final whole = _class('2026-03-02T10:00:00Z', '2026-03-02T11:00:00Z', ['ada']);
    for (final end in [null, '2026-03-03T09:00:00Z']) {
      final hours = teacherHoursOf(_read([whole, _class('2026-03-03T10:00:00Z', end, ['ada'])]));
      expect((hours.unreadable, hours.teachers), (true, const <TeacherHoursRow>[]));
    }
  });

  final two = [
    [_class('2026-03-02T10:00:00Z', '2026-03-02T11:00:00Z', ['ada'])],
    [_class('2026-03-03T10:00:00Z', '2026-03-03T11:00:00Z', ['ada'])],
  ];

  test('every page is read', () async {
    final pages = _Pages(two);
    expect((await (await reader(pages)).read(asked.future)).teachers.single.minutes, 120);
    expect(pages.asked, [null, 1]);
  });

  test('without the right to see people nothing is asked', () async {
    final pages = _Pages(two);
    final c = ProviderContainer(overrides: [
      sessionRowsRepositoryProvider.overrideWithValue(pages),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances}),
      biTeacherNamesShownProvider.overrideWith((ref, _) async => null),
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
    ]);
    addTearDown(c.dispose);
    c.listen(asked, (_, _) {});
    await expectLater(c.read(asked.future), throwsA(isA<KpiForbidden>()));
    expect(pages.asked, isEmpty);
  });

  /// Changes something by [change] while the answer is on its way, and answers what is shown once it arrived.
  Future<AsyncValue<TeacherHours>> meanwhile(void Function(ProviderContainer c) change) async {
    final pages = _Pages(two)..gate = Completer();
    final c = await reader(pages);
    await pumpEventQueue();
    expect(pages.asked, [null], reason: 'the answer is on its way');
    change(c);
    await pumpEventQueue();
    pages.gate!.complete();
    await pumpEventQueue();
    return c.read(asked);
  }

  test('an answer that arrives after the right was taken away is dropped', () async {
    final shown = await meanwhile((c) => c.read(_rights.notifier).put(const {}));
    expect(shown.error, isA<KpiForbidden>());
    expect(shown.value, isNull);
  });

  test('an answer that arrives after the business changed is dropped', () async {
    final shown = await meanwhile((c) => c.read(_open.notifier).put('another'));
    expect(shown.error, isA<KpiForbidden>());
    expect(shown.value, isNull);
  });

  test('an answer that arrives after filming began names nobody truly', () async {
    final shown = await meanwhile((c) => c.read(_name.notifier).put((id, name) => 'Invented $id'));
    expect(shown.value!.teachers.single.name, 'Invented ada');
  });
}
