// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo puts a class on the timetable in one write as the server does (supabase/tests/database/899_first_class.sql):
// the class, who gives it and an entry for each weekday, or nothing at all, with the same refusals.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart' show demoClassesOf;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/sessions/domain/first_class.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The Demo's business the visitor manages, as its own providers answer.
class _Studio {
  _Studio(this.fixture, this.container, this.workspaceId, this.me);

  final DemoFixture fixture;
  final ProviderContainer container;
  final String workspaceId;

  /// The visitor's own member.
  final String me;

  SessionTimetableRepository get timetable => container.read(sessionTimetableRepositoryProvider);
  SessionResourceRepository get resources => container.read(sessionResourceRepositoryProvider);
  List<ServiceItem> get services => fixture.money.services;

  /// The first day the entries are given: the Monday after the Demo's day.
  DateTime get monday {
    final now = fixture.money.clock(), day = DateTime(now.year, now.month, now.day);
    return DateTime(day.year, day.month, day.day + 8 - day.weekday);
  }

  /// A class on [days] at [start], in the shape of the server's test.
  FirstClass draft({
    NewClass? made = flow,
    String serviceId = newClassId,
    String teacher = callerAsTeacher,
    List<SessionLeader>? leaders,
    String? roomId,
    Set<int> days = const {DateTime.sunday},
    int start = 22 * 60,
    int places = 12,
  }) => FirstClass(
    made: made,
    weekdays: days,
    entry: TimetableEntryDraft(
      serviceId: made == null ? serviceId : newClassId,
      practitionerId: teacher,
      leaders: leaders,
      roomId: roomId,
      weekday: DateTime.monday,
      startMinute: start,
      durationMinutes: 60,
      capacity: places,
      validFrom: monday,
    ),
  );

  Future<TimetableSaved> save(FirstClass draft, {String request = 'r-1'}) =>
      timetable.saveFirstClass(workspaceId, draft, requestId: request);

  /// How many services, practitioners and entries the business has.
  Future<(int, int, int)> held() async => (
    services.length,
    (await resources.practitioners(workspaceId)).length,
    (await timetable.entries(workspaceId)).length,
  );

  /// Saves [draft], expects the refusal [code] with [details], and that nothing of it stays.
  Future<PostgrestException> refused(FirstClass draft, String code, Object? details, {String request = 'r-no'}) async {
    final before = await held();
    final refusal = await save(draft, request: request).then<Object?>((_) => null, onError: (Object e) => e);
    expect(refusal, isA<PostgrestException>().having((e) => (e.code, e.details), 'refusal', (code, details)));
    expect(await held(), before, reason: 'a refused class leaves nothing');
    return refusal! as PostgrestException;
  }
}

/// A class that does not exist yet.
const flow = NewClass(
  name: 'Vinyasa flow',
  priceMinor: 1800,
  places: 12,
  fields: {'duration_minutes': 60, 'supply_class': 'general', 'vat_rate_id': null, 'is_public': false},
);

Future<_Studio> _open([List<Override> more = const []]) async {
  final fixture = DemoFixture.build();
  final container = ProviderContainer(overrides: [...demoOverrides(fixture), ...more]);
  addTearDown(container.dispose);
  container.listen(authStateProvider, (_, _) {});
  await container.read(authStateProvider.future);
  final workspace = (await container.read(currentWorkspaceProvider.future))!;
  final member = (await container.read(myMemberProvider.future))!;
  await container.read(myProfileProvider.future);
  return _Studio(fixture, container, workspace.id, member.id);
}

void main() {
  test('one call makes the service, the practitioner and the entry', () async {
    final studio = await _open();
    final (services, people, entries) = await studio.held();
    final before = await studio.timetable.entries(studio.workspaceId);
    final saved = await studio.save(studio.draft());
    expect(await studio.held(), (services + 1, people + 1, entries + 1));
    expect(saved.made, greaterThan(0));

    final service = studio.services.singleWhere((s) => s.name == 'Vinyasa flow');
    expect((service.priceCents, service.durationMinutes, service.supplyClass, service.isPublic), (1800, 60, SupplyClass.general, false));
    expect(
      (service.session.offeredAs, service.session.usualCapacity, service.session.delivery),
      (ServiceOffer.klass, 12, ServiceDelivery.onSite),
    );
    final after = await studio.timetable.entries(studio.workspaceId);
    expect([for (final e in before) after.any((a) => a.id == e.id && a.revision == e.revision)], everyElement(isTrue),
        reason: 'the classes the Demo starts with stay');
    final entry = after.singleWhere((e) => e.id == saved.entryId);
    expect((entry.serviceId, entry.weekday, entry.roomId), (service.id, DateTime.sunday, null));

    final teacher = (await studio.resources.practitioners(studio.workspaceId)).singleWhere((p) => p.id == entry.practitionerId);
    final name = studio.container.read(myProfileProvider).value!.displayName.trim();
    expect((teacher.displayName, teacher.memberId, teacher.linkedToMember, teacher.publicConsent), (name, studio.me, true, false),
        reason: 'whoever gives the first class is its teacher with their own account, without a consent');
    expect(teacher.serviceIds, {service.id});
  });

  test('the week, the classes to book and its price know the new class', () async {
    final studio = await _open();
    await studio.save(studio.draft());
    final from = studio.monday.toUtc(), to = from.add(const Duration(days: 8));
    final planned = await studio.container.read(sessionPlanReaderProvider).sessions(studio.workspaceId, from: from, to: to);
    expect(planned.map((s) => s.serviceName), contains('Vinyasa flow'));
    final week = demoClassesOf(studio.fixture.money);
    expect((await week.book.upcoming(studio.workspaceId, from: from, to: to)).map((s) => s.serviceName), contains('Vinyasa flow'));
  });

  test('the same request answers the same and makes nothing, also while the first is under way', () async {
    final studio = await _open();
    final [first, twin] = await Future.wait([studio.save(studio.draft()), studio.save(studio.draft())]);
    final held = await studio.held();
    final again = await studio.save(studio.draft());
    expect((twin.entryId, again.entryId), (first.entryId, first.entryId));
    expect(await studio.held(), held);
    expect((await studio.timetable.entries(studio.workspaceId)).where((e) => e.id == first.entryId), hasLength(1));
    await studio.refused(studio.draft(days: {DateTime.saturday}), DkCode.dkg07, null, request: 'r-1');
  });

  test('the second class of the caller makes no second practitioner', () async {
    final studio = await _open();
    await studio.save(studio.draft());
    final (services, people, entries) = await studio.held();
    await studio.save(studio.draft(days: {DateTime.saturday}), request: 'r-2');
    expect(await studio.held(), (services + 1, people, entries + 1));
    final mine = (await studio.resources.practitioners(studio.workspaceId)).singleWhere((p) => p.memberId == studio.me);
    expect(mine.serviceIds, hasLength(2));
  });

  test('two weekdays make two entries', () async {
    final studio = await _open();
    final (services, people, entries) = await studio.held();
    await studio.save(studio.draft(days: {DateTime.sunday, DateTime.saturday}));
    expect(await studio.held(), (services + 1, people + 1, entries + 2));
  });

  test('a teacher taken leaves nothing, and a clash on the second weekday nothing of the first', () async {
    final studio = await _open();
    await studio.save(studio.draft());
    final taken = await studio.refused(studio.draft(), DkCode.dko02, 'practitioner_taken');
    expect(taken.hint, isNotEmpty, reason: 'the day it clashes on');
    await studio.refused(studio.draft(days: {DateTime.saturday, DateTime.sunday}), DkCode.dko02, 'practitioner_taken');
    // a refused request may be sent again once the clash is gone
    await studio.save(studio.draft(days: {DateTime.saturday}), request: 'r-no');
  });

  test('a room taken leaves nothing', () async {
    final studio = await _open();
    final room = await studio.resources.saveRoom(studio.workspaceId, (name: 'Loft', kind: '', capacity: 20, place: null));
    final people = await studio.resources.practitioners(studio.workspaceId);
    await studio.save(studio.draft(roomId: room.id));
    await studio.refused(studio.draft(teacher: people.first.id, roomId: room.id), DkCode.dko02, 'room_taken');
  });

  test('someone else who leads the class is taken', () async {
    final studio = await _open();
    final ana = (await studio.resources.practitioners(studio.workspaceId)).firstWhere((p) => !p.retired).id;
    await studio.save(studio.draft(teacher: ana));
    await studio.refused(
      studio.draft(leaders: [const SessionLeader(callerAsTeacher), SessionLeader(ana)]),
      DkCode.dko02,
      '{"reason":"leader_taken","practitioner_id":"$ana"}',
    );
  });

  test('a room holds as many as it has places, and is one of this business', () async {
    final studio = await _open();
    final room = await studio.resources.saveRoom(studio.workspaceId, (name: 'Loft', kind: '', capacity: 8, place: null));
    final small = await studio.refused(studio.draft(roomId: room.id), DkCode.dko01, 'room_too_small');
    expect(small.hint, '8');
    await studio.refused(studio.draft(roomId: 'theirs'), PgCode.foreignKeyViolation, null);
  });

  test('a teacher who exists gives the class from now on, and keeps the rest', () async {
    final studio = await _open();
    final other = await studio.save(studio.draft(), request: 'r-0');
    final service = (await studio.timetable.entries(studio.workspaceId)).singleWhere((e) => e.id == other.entryId).serviceId;
    final ana = (await studio.resources.practitioners(studio.workspaceId))
        .firstWhere((p) => !p.retired && p.hours.isNotEmpty && p.serviceIds.isNotEmpty);
    final (services, people, entries) = await studio.held();
    await studio.save(studio.draft(made: null, serviceId: service, teacher: ana.id, days: {DateTime.friday, DateTime.saturday}, start: 23 * 60));
    expect(await studio.held(), (services, people, entries + 2));
    final now = (await studio.resources.practitioners(studio.workspaceId)).singleWhere((p) => p.id == ana.id);
    expect(now.serviceIds, {...ana.serviceIds, service});
    expect((now.hours, now.exceptions, now.travelMinutes, now.publicLines, now.publicConsent, now.memberId),
        (ana.hours, ana.exceptions, ana.travelMinutes, ana.publicLines, ana.publicConsent, ana.memberId));
    expect(now.revision, greaterThan(ana.revision), reason: 'a sheet read before is not saved over it');
  });

  test('the caller leads a new class with a teacher who exists, and both give it', () async {
    final studio = await _open();
    final ana = (await studio.resources.practitioners(studio.workspaceId)).firstWhere((p) => !p.retired);
    final saved = await studio.save(studio.draft(
      teacher: ana.id,
      leaders: [SessionLeader(ana.id), const SessionLeader(callerAsTeacher)],
    ));
    final entry = (await studio.timetable.entries(studio.workspaceId)).singleWhere((e) => e.id == saved.entryId);
    final people = await studio.resources.practitioners(studio.workspaceId);
    expect(entry.practitionerId, ana.id);
    expect([for (final l in entry.leaders) l.practitionerId], [ana.id, people.singleWhere((p) => p.memberId == studio.me).id]);
    expect(people.where((p) => p.serviceIds.contains(entry.serviceId)), hasLength(2));
  });

  test('what the server refuses about the class, its days and its teacher', () async {
    final studio = await _open();
    NewClass named(String name, {String? rate}) =>
        NewClass(name: name, priceMinor: 1800, places: 12, fields: {...flow.fields, 'vat_rate_id': rate});
    await studio.refused(studio.draft(made: named(' ')), PgCode.invalidParameterValue, null);
    await studio.refused(studio.draft(made: named('No', rate: 'theirs')), DkCode.dkg11, '{"field":"vat_rate_id","reason":"vat_rate_unknown"}');
    await studio.refused(studio.draft(days: const {}), DkCode.dko01, 'weekdays_malformed');
    await studio.refused(studio.draft(days: const {8}), DkCode.dko01, 'weekdays_malformed');
    await studio.refused(studio.draft(teacher: 'theirs'), DkCode.dko01, 'practitioner_unknown');
    await studio.refused(studio.draft(made: null, serviceId: 'theirs'), DkCode.dko01, 'service_not_offered');
    final goods = studio.services.firstWhere((s) => !s.session.offered);
    await studio.refused(studio.draft(made: null, serviceId: goods.id), DkCode.dko01, 'service_not_offered');
  });

  test('an account without a name gives no class', () async {
    final studio = await _open([
      myProfileProvider.overrideWith((ref) async => null),
    ]);
    await studio.refused(studio.draft(), DkCode.dko01, 'practitioner_name_missing');
  });

  test('nobody writes it without the right to the services, nor while the sessions are off', () async {
    final member = await _open([myPermissionsProvider.overrideWithValue(const <WorkspacePermission>{})]);
    await member.refused(member.draft(), DkCode.dkn01, null);
    final off = await _open([
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.sessions)),
    ]);
    await off.refused(off.draft(), DkCode.dkn01, null);
  });
}
