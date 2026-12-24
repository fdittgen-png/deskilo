// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's lists behind the figures on classes, by the server's rules: whole days of the business's own calendar, also
// over a clock change; a pass with at most two classes or fourteen days; and in the Demo's studio the tile, the list and
// the pages it is taken from say the same.
import 'package:deskilo/core/demo/data/demo_session_analysis.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/providers/session_analysis_providers.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The classes given, as the booking page reads them: those that start in the time asked.
class _Booking implements SessionBookingPort {
  _Booking(this.classes);

  final List<BookableSession> classes;

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async => [
    for (final c in classes)
      if (!c.startsAt.isBefore(from) && c.startsAt.isBefore(to)) c,
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One customer who holds [holdings].
class _Customers implements DeskCustomersPort {
  _Customers(this.holdings);

  final List<DeskHolding> holdings;

  @override
  Future<DeskCustomers> read(String workspaceId) async => DeskCustomers(
    scope: DeskCustomerScope.all,
    customers: [DeskCustomer(memberId: 'm-1', name: 'Clara', holdings: holdings)],
  );

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async => const [];
}

BookableSession _class(String id, String startsAt, {bool appointment = false}) => BookableSession(
  id: id,
  serviceName: id,
  startsAt: DateTime.parse(startsAt),
  endsAt: DateTime.parse(startsAt).add(const Duration(hours: 1)),
  capacity: 12,
  taken: 4,
  appointment: appointment,
);

DeskHolding _pass(String name, {int? left, String? until, bool pending = false, DateTime? frozen}) => DeskHolding(
  name: name,
  kind: SessionProductKind.sessionPass,
  sessionsLeft: left,
  validUntil: until == null ? null : DateTime.parse(until),
  pending: pending,
  frozenUntil: frozen,
);

DemoSessionAnalysis _analysis({
  List<BookableSession> classes = const [],
  List<DeskHolding> holdings = const [],
  String now = '2026-10-21T10:00:00Z',
}) => DemoSessionAnalysis(
  booking: _Booking(classes),
  customers: _Customers(holdings),
  now: () => DateTime.parse(now),
  zoneOf: (_) => 'Europe/Paris',
);

void main() {
  test('seven whole days, over the night the clock goes back', () async {
    // Paris is two hours ahead until 25 October 2026 and one hour after it; the seventh day is the 27th
    final ahead = await _analysis(classes: [
      _class('this morning', '2026-10-21T06:00:00Z'),
      _class('yesterday', '2026-10-20T21:30:00Z'),
      _class('23:30 of the 7th day', '2026-10-27T22:30:00Z'),
      _class('00:30 of the 8th day', '2026-10-27T23:30:00Z'),
      _class('an appointment', '2026-10-22T08:00:00Z', appointment: true),
    ]).classesAhead('ws');
    expect([for (final c in ahead.classes) c.service], ['this morning', '23:30 of the 7th day']);
    expect(ahead.days, 7);
  });

  test('two classes or fourteen days end soon; three, fifteen, used up, over, unpaid and frozen do not', () async {
    final ending = await _analysis(holdings: [
      _pass('two classes', left: 2),
      _pass('three classes', left: 3),
      _pass('fourteen days', left: 9, until: '2026-11-04'),
      _pass('fifteen days', left: 9, until: '2026-11-05'),
      _pass('today is its last', left: 9, until: '2026-10-21'),
      _pass('used up', left: 0, until: '2026-10-25'),
      _pass('over', left: 1, until: '2026-10-20'),
      _pass('unpaid', left: 1, pending: true),
      _pass('frozen', left: 1, frozen: DateTime(2026, 11)),
      const DeskHolding(name: 'a membership', kind: SessionProductKind.membership),
    ]).passesEnding('ws');
    expect([for (final p in ending.passes) p.pass], ['two classes', 'fourteen days', 'today is its last']);
  });

  test('in the Demo studio each tile counts its own list', () async {
    final fixture = DemoFixture.build()..revealStudio();
    final studio = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoStudioSpaceId);
    final container = ProviderContainer(
      overrides: [...demoOverrides(fixture), currentWorkspaceProvider.overrideWith((ref) async => studio)],
    );
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final month = yearMonth(fixture.seededAt.year, fixture.seededAt.month);
    final kpis = container.read(overviewKpiRepositoryProvider);
    Future<OverviewFigure> figure(String id) => kpis.figure(studio.id, id, fromMonth: month, toMonth: month);
    final lists = container.read(sessionAnalysisPortProvider);

    final ahead = await lists.classesAhead(studio.id);
    final places = await figure(classPlacesKpiId);
    expect(ahead.classes, isNotEmpty);
    expect(places.places, ahead.classes.fold<int>(0, (s, c) => s + c.places));
    expect(places.value, ahead.classes.fold<int>(0, (s, c) => s + c.taken));

    final ending = await lists.passesEnding(studio.id);
    expect((await figure(passesEndingKpiId)).value, ending.passes.length);

    final members = await figure(activeMembershipsKpiId);
    expect(members.value, lessThan(members.people!), reason: 'most customers of the studio hold no membership');
  });
}
