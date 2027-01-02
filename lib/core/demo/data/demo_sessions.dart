// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630, #3632, #3633 -- the Demo's sessions: the reference business's rooms and practitioners (a service is offered as a
// session when the money fake's service says so), its bookings, one book per business on the Demo's clock, and the
// passes and memberships it sells, and what a person holds of them. #4352: how its practitioners work for it.
//
// #3631 (studio S2) -- its timetable, in memory: the sessions are made from the business's day in its zone, starting
// from the Demo's own timetable, Yoga twice a week.
//
// #3632 (studio S3) -- the Demo's session bookings, as 1078 keeps them: the sessions the business's timetable makes
// (demo_class_week.dart), a place per booking up to the class's size, a waiting list behind it, a freed place going to
// the first person waiting, a cancellation after the deadline marked late, and the same request answering the same
// booking. Whoever reads their bookings the first time finds each state once: booked, waiting, a place given to them
// from the list, cancelled because the class was called off (#3639), and cancelled late.
//
// And a class joined on request in Studio Brighton: Advanced inversions with Dalia in Studio A on Saturdays, six places.
// The requests are about the Saturday at least two days ahead (one may still be sent, requests closing a day before) and
// about the Saturday before. One place is
// taken: Ellie's, given by her accepted request (the Demo counts the others, it does not name them); the requests
// themselves are kept by DemoSessionJoinRequests, at the end of this file.
import 'dart:async' show unawaited;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatRegimeFromWire;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderListenableSelect, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../calendar/calendar_item.dart';
import '../../calendar/class_role.dart';
import '../../codes/dk_code.dart';
import '../../people/same_person_port_provider.dart';
import '../../places/plan_places_provider.dart';
import '../../settings/setting_defaults.g.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../demo_clock.dart' show demoDateOf;
import '../demo_names.dart';
import '../demo_purchasing_overrides.dart' show demoActivityPlaces;
import '../demo_space_ids.dart' show demoFirstSpaceId, demoPracticeSpaceId, demoStudioSpaceId;
import '../demo_table.dart';
// the workspace's providers through the Demo's door to the features, which counts its imports once
import '../routing/demo_routing_features.dart'
    show
        MemberStatus,
        WorkspaceFeature,
        WorkspacePermission,
        billingCustomerRepositoryProvider,
        closureDaysProvider,
        currentWorkspaceProvider,
        enabledFeaturesSyncProvider,
        eventsProvider,
        invoicesProvider,
        memberNamesProvider,
        myMemberProvider,
        myPermissionsProvider,
        myProfileProvider,
        termsDueOnProvider,
        workspaceMembersProvider;
import '../seed/demo_class_bookings.dart';
import '../seed/demo_course_features.dart';
import '../seed/demo_pass_invoice.dart';
import '../seed/demo_practice_seed.dart' show demoPracticeClients;
import '../seed/demo_session_seed.dart';
import '../seed/demo_studio_course.dart';
import '../seed/demo_studio_history_money.dart' show demoStudioHistoryOf, demoStudioInvoiceIdOf;
import '../seed/demo_studio_history_seed.dart';
import '../seed/demo_studio_leaders.dart';
import 'demo_absences.dart';
import 'demo_class_week.dart';
import 'demo_money.dart';
import 'demo_same_person.dart';
import 'demo_session_clients.dart';
import 'demo_session_courses.dart';
import 'demo_session_fees.dart';
import 'demo_session_kpi.dart';
import 'demo_session_notes.dart';
import 'demo_session_sales.dart' show noteDemoPassSale;
import 'fake_billing_customers.dart' show FakeBillingCustomerRepository;
import 'money/demo_invoice_standing.dart' show demoPaidAnswer;
import 'money/demo_use_catalogue.dart' show demoUseCatalogueOverride;

/// The rate cards of a Demo business, as its rentals keep them.
typedef DemoRoomRates = RoomRates;

/// The rooms, their kinds and the practitioners of the Demo's businesses, held against its services and its members.
InMemorySessionResources _demoSessionResources(Ref ref, DemoMoney money) {
  final kept = InMemorySessionResources(
    rooms: demoSessionRooms,
    practitioners: demoSessionPractitioners,
    plan: () => ref.read(planPlacesProvider.future),
    engagements: switch (ref.watch(practitionerEngagementReaderProvider)) {
      final InMemoryPractitionerEngagements e => e,
      _ => null,
    },
    offered: (ws, id) async =>
        (await money.commercialTerms.fetchServices(
          ws,
          includeInactive: true,
        )).any((s) => s.id == id && s.session.offered),
    // the kinds its services ask for are in the list, as the server's rule has it
    serviceKinds: (ws) async =>
        (await money.commercialTerms.fetchServices(ws, includeInactive: true)).map((s) => s.session.roomKind),
    activeMembers: (ws) async => {
      for (final m in await ref.read(workspaceMembersProvider.future))
        if (m.status == MemberStatus.active) m.id,
    },
  );
  // where a room stands now is read by the lease of the premises too
  demoClassesOf(money).roomsKept = () => kept.rooms(demoClassesOf(money).workspaceId);
  return kept;
}

/// The engagements of a business as they stand now, with those added on a teacher's sheet; those of the seed where the
/// sessions are read from elsewhere.
List<PractitionerEngagement> Function(String workspaceId) demoEngagementsNow(Ref ref) =>
    switch (ref.watch(practitionerEngagementReaderProvider)) {
      final InMemoryPractitionerEngagements now => now.held,
      _ => (workspaceId) => demoPractitionerEngagements[workspaceId] ?? const [],
    };

/// The clients who came back to the business of [money] over the years.
List<SessionClient> _returningTo(DemoMoney money) =>
    demoReturningClients(money.clock(), SessionClient.new, workspaceId: demoClassesOf(money).workspaceId);

/// The name of a member of the open business, empty while the names are on the way.
String Function(String memberId) _demoNames(Ref ref) => (id) => ref.read(memberNamesProvider).value?[id] ?? '';

/// The overrides of the sessions in the business whose money is [money] and whose time zone is named by [zone]; a kept
/// appointment deposit is treated as [keptTreatment] reads the business's setting ('' : not chosen), and its rooms are
/// hired out at its [roomRates], read only when a price is asked: the first read of the rentals books them.
List<Override> demoSessionOverrides(DemoMoney Function(Ref ref) money, String? Function(Ref ref) zone,
    Future<String> Function(Ref ref, String workspaceId) keptTreatment, DemoRoomRates roomRates) => [
  practitionerEngagementReaderProvider.overrideWith(
    (ref) => InMemoryPractitionerEngagements(engagements: demoPractitionerEngagements)),
  // what the freelance teachers among them earn
  demoSessionFeesOverride(money),
  // the sessions waiting for their engagement, over the same engagements the practitioners' sheets change
  sessionEngagementPortProvider.overrideWith(
    (ref) => InMemorySessionEngagements(
      engagements: ref.watch(practitionerEngagementReaderProvider),
      sessions: demoEngagementSessions(demoDateOf(money(ref).clock())),
      now: money(ref).clock)),
  sessionResourceRepositoryProvider.overrideWith((ref) => _demoSessionResources(ref, money(ref))),
  samePersonPortProvider.overrideWith(
    (ref) => DemoSamePerson(
      ref,
      membersOf: (workspaceId) => demoMembersToCompare(ref, workspaceId),
      teachersOf: (workspaceId) async => [
        for (final t in await ref.read(sessionResourceRepositoryProvider).practitioners(workspaceId))
          (id: t.id, name: t.displayName, retired: t.retired),
      ],
    ),
  ),
  sessionBookingPortProvider.overrideWith((ref) {
    // what a customer holds pays for the class they book: the store is there before the first booking
    ref.read(deskTasksPortProvider);
    return _bookingNamedFor(ref, _demoSessionBookingOf(money(ref), money(ref).clock));
  }),
  // the courses among them, booked whole
  sessionCoursePortProvider.overrideWith((ref) => _demoCoursesOf(ref, money(ref))),
  // what those classes cost the person who looks, and what their passes pay
  classPricePortProvider.overrideWith((ref) => InMemoryClassPrices(
    ref.watch(sessionBookingPortProvider),
    (ws, s) => _demoClassPrice(ref, money(ref), ws, s),
  )),
  // the requests to join a class, in the same book: whoever books for anyone decides them
  sessionJoinRequestPortProvider.overrideWith((ref) => DemoSessionJoinRequests(
    _demoSessionBookingOf(money(ref), money(ref).clock),
    me: () => ref.read(myMemberProvider).value?.id ?? '',
    decides: () => _booksForAnyone(ref),
    now: money(ref).clock,
    nameOf: (id) => ref.read(memberNamesProvider).value?[id] ?? '',
  )),
  sessionNoteSeedProvider.overrideWith((ref) => demoSessionNotes(money(ref).clock(), SessionNote.new)), // #5253
  // #3637 -- the appointments, booked into the same book as the classes
  appointmentPortProvider.overrideWith((ref) {
    final appointments = demoAppointmentsOf(money(ref));
    // they outlive this reader, which the rules ask
    ref.onDispose(() => appointments.places = null);
    return appointments
      ..places = _demoPlaces(ref, money(ref))
      ..deposits.outcomes.keptTreatment = (ws) => keptTreatment(ref, ws);
  }),
  // the time people are away, and the requests for a substitute: events of the business that whoever decides answers
  memberAbsencePortProvider.overrideWith((ref) => _demoAbsences(ref, money(ref))),
  sessionSubstitutePortProvider.overrideWith((ref) => _demoSubstitutes(ref, money(ref))),
  // #5348 -- the desk's reassignment, on the same appointments
  appointmentReassignPortProvider.overrideWith((ref) => switch (ref.watch(appointmentPortProvider)) {
    final DemoAppointments a => a,
    _ => throw StateError('the Demo keeps its appointments in memory'),
  }),
  // #3635 #4356 -- the studio's clients, and an appointment booked for one in the same book
  sessionClientsPortProvider.overrideWith((ref) => InMemorySessionClients(ref.watch(appointmentPortProvider),
      returning: _returningTo(money(ref)),
      customers: (ws) => _demoCustomersFound(ref, ws))),
  // #3635 -- today's rosters: a class under way with each state once; the door's badges resolve over them
  sessionRosterPortProvider.overrideWith((ref) {
    final clock = money(ref).clock;
    // a place is owed in the currency the business invoices in, as its courses are
    final currency = money(ref).standaloneInvoiceCommands.currency;
    final week = demoClassesOf(money(ref));
    final book = _bookingNamedFor(ref, week.book);
    return DemoSessionRoster(book, sessions: const [], now: clock, badgeHolder: demoDoorHolder,
      // the person of the reference business gives the classes of its first teacher
      mine: {
        if (week.workspaceId == demoFirstSpaceId)
          for (final s in demoSessionRosters(clock()).sessions)
            if (demoSessionRosters(clock()).mine.contains(s.sessionId)) demoTodayClassId(s.sessionId, s.startsAt),
      },
      payments: _demoPlacePayments(ref, book, money(ref), currency),
      tellsMoney: () => ref.read(myPermissionsProvider).any(
        (p) => p == WorkspacePermission.manageBilling || p == WorkspacePermission.manageServices),
      nameOf: _demoNames(ref))
      // a class is one's own for each of its leaders, whether they teach or organise it
      ..practitioner = (() => demoPractitionerOf(ref.read(currentWorkspaceProvider).value?.id ?? '',
          ref.read(myMemberProvider).value?.id))
      ..checkInOpens = const Duration(minutes: SettingDefaults.sessionsCheckInOpensMinutes)
      ..onClientMade = _demoClientsOf(ref).add
      ..courses = DemoClassRosters(book, _demoCoursesOf(ref, money(ref)), currency: currency,
          nameOf: (id) => ref.read(memberNamesProvider).value?[id] ?? '',
          practitioners: _practitioners(week.workspaceId));
  }),
  // the desk books a client into a class, over the same rosters and the same clients
  clientBookingPortProvider.overrideWith((ref) {
    final charged = ref.watch(currentWorkspaceProvider.select(
        (w) => vatRegimeFromWire(w.value?.vatRegime ?? '') == VatRegime.vatRegistered));
    return InMemoryClientBooking(
      _demoRosterOf(ref),
      // the appointments switched off are not offered, as the server leaves them out
      appointments: (ws) async => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments)
          ? _demoClientsOf(ref).options(ws)
          : const [],
      vatPercent: charged ? money(ref).vatRates.where((r) => r.isDefault).firstOrNull?.percent : null,
      passName: DemoNames.of(DemoName.tenClassCard),
      booksForAnyone: () => _booksForAnyone(ref),
    );
  }),
  // #3633 -- the passes and memberships the studio sells
  sessionProductRepositoryProvider.overrideWith(
    (ref) => InMemorySessionProducts(products: demoSessionProducts),
  ),
  sessionTimetableRepositoryProvider.overrideWith(
    (ref) => _demoTimetable(ref, money(ref), () => workspaceLocationOf(zone(ref) ?? 'UTC')),
  ),
  // #4690 1b -- no class room is placed on the Demo's plan yet (step 6): no room is booked
  roomBookedSpansProvider.overrideWith((ref, week) async => const []),
  // #3636 -- the planner's week: the sessions the Demo's timetable makes, named by the money fake's services
  sessionPlanReaderProvider.overrideWith(
    (ref) {
      // the timetable first: it carries the business's clock and its closed days
      ref.watch(sessionTimetableRepositoryProvider);
      return demoClassesOf(money(ref)).plan;
    },
  ),
  // #3636 -- the planner's drafts, published onto the Demo's timetable
  sessionChangeSetPortProvider.overrideWith(
    (ref) => switch (ref.watch(sessionTimetableRepositoryProvider)) {
      final InMemorySessionTimetable t => InMemorySessionChangeSets(t),
      _ => throw StateError('the Demo keeps its timetable in memory'),
    },
  ),
  // #4718 -- the business's one catalogue: its coworking passes and shares beside the studio's products
  demoUseCatalogueOverride(money, (ref, ws) async => [
    for (final p in await ref.read(sessionProductRepositoryProvider).products(ws))
      (id: p.id, kind: p.kind.wire, name: p.name, priceMinor: p.priceMinor, currency: p.currency, active: p.active,
       sessions: p.sessions, validityDays: p.validityDays, quota: p.quota, quotaPeriod: p.quotaPeriod?.name,
       categoryIds: p.categoryIds),
  ]),
  ..._demoRoomOverrides(money, zone, roomRates),
  ..._demoDeskOverrides(money),
  // #3639 -- the notices the Demo's person gets: every one, until they turn one off
  // the reference business sells session passes: the end of one is offered too
  sessionNoticeChoicesPortProvider.overrideWith((ref) => InMemorySessionNoticeChoices(passes: true)),
];

/// The appointments of each Demo business, by its book: one that is handed to somebody else stays theirs while a visitor
/// changes whom they look through.
final _appointmentsOf = Expando<DemoAppointments>('demo appointments');

/// The appointments of the business whose money is [money]; nobody is offered a time at which its practitioner is away.
DemoAppointments demoAppointmentsOf(DemoMoney money) {
  final book = _demoSessionBookingOf(money, money.clock);
  return _appointmentsOf[book] ??= DemoAppointments(money, book)
    ..away = (practitionerId, from, to) => switch (_practitioners(demoClassesOf(money).workspaceId)
        .where((p) => p.id == practitionerId).firstOrNull?.memberId) {
      final memberId? => demoAbsenceStoreOf(money).isAway(memberId, from, to),
      null => false,
    };
}

/// The requests for a substitute of the business whose money is [money], asked by whoever reads.
DemoSessionSubstitute _demoSubstitutes(Ref ref, DemoMoney money) =>
    switch ((ref.watch(sessionRosterPortProvider), money.eventRepository)) {
      (final DemoSessionRoster roster, final events?) => DemoSessionSubstitute(roster, events,
          me: () => ref.read(myMemberProvider).value?.id ?? '', filed: () => ref.container.invalidate(eventsProvider)),
      _ => throw StateError('the Demo keeps its rosters and its requests in memory'),
    };

/// The absences kept for the business whose money is [money], told who reads them and what they may do.
DemoMemberAbsences _demoAbsences(Ref ref, DemoMoney money) {
  final ws = demoClassesOf(money).workspaceId;
  bool holds(WorkspacePermission p) => ref.read(myPermissionsProvider).contains(p);
  // kept warm: the list names a person who gives no session at once
  ref.listen(memberNamesProvider, (_, _) => ref.container.invalidate(absencesProvider));
  final store = demoAbsenceStoreOf(money);
  ref.onDispose(() => store
    ..filed = null
    ..answered = null);
  return store
    ..reader = (() => (
      memberId: ref.read(myMemberProvider).value?.id ?? '',
      manages: holds(WorkspacePermission.manageMembers),
      plans: holds(WorkspacePermission.manageServices),
      decides: holds(WorkspacePermission.manageMembers),
    ))
    ..personOf = ((id) => _practitioners(ws).where((p) => p.memberId == id).firstOrNull?.displayName ??
        ref.read(memberNamesProvider).value?[id] ?? '')
    ..sessionsOf = ((memberId, from, to) async {
      final names = holds(WorkspacePermission.viewRoster) || holds(WorkspacePermission.manageServices)
          ? await ref.read(memberNamesProvider.future)
          : null;
      return demoSessionsTouched(money, demoAppointmentsOf(money), memberId: memberId, from: from, to: to,
          nameOf: names == null ? null : (id) => names[id] ?? '');
    })
    ..filed = (() => ref.container.invalidate(eventsProvider))
    ..answered = (() => ref.container.invalidate(absencesProvider));
}

/// Where and by whom the services of the business are given: its activities and the engagements of its people, as whoever
/// looks at the Demo left them in the sheets.
SessionPlaces _demoPlaces(Ref ref, DemoMoney money) => SessionPlaces(
  activityOf: (ws, serviceId) =>
      demoActivityPlaces(ref, ws, money.services.where((s) => s.id == serviceId).firstOrNull?.categoryId),
  engagementsOf: (ws, practitionerId) => switch (ref.read(practitionerEngagementReaderProvider)) {
    final InMemoryPractitionerEngagements all => [
      for (final e in all.held(ws))
        if (e.practitionerId == practitionerId) e,
    ],
    _ => const [],
  },
);

/// The timetable of the business whose money is [money] and whose clock is that of [zone], which starts with the Demo's own;
/// a course put on it is booked in the same book as the classes, and steps over the business's closed days.
InMemorySessionTimetable _demoTimetable(Ref ref, DemoMoney money, tz.Location Function() zone) {
  final week = demoClassesOf(money);
  week.roomsNow = () => ref.read(sessionResourceRepositoryProvider).rooms(week.workspaceId);
  // Me reads the same classes after the business is closed
  ref.onDispose(() {
    week.roomsNow = null;
    week.timetable.places = null;
  });
  return week.timetable
    ..changed = week.book.refresh
    ..places = _demoPlaces(ref, money)
    ..placesBooked = ((entry, date) => week.book.sessionOf(demoSessionIdOf(entry, date))?.taken ?? 1)
    ..practitioners = ((ws) => ref.read(sessionResourceRepositoryProvider).practitioners(ws))
    // the most the sheets offer, so the Demo refuses what they do not
    ..maxLeaders = ((ws) => ref.read(sessionMaxLeadersProvider(ws)))
    ..firstClass = switch (ref.watch(sessionResourceRepositoryProvider)) {
      final InMemorySessionResources people => _demoFirstClass(ref, money, people),
      _ => null,
    }
    ..isCourse = ((ws, id) async => money.services.any((s) => s.id == id && s.session.offeredAs?.wire == 'course'))
    ..onCourseSaved = (ws, entry) async {
      final closed = {for (final c in await ref.read(closureDaysProvider.future)) c.day};
      week.book.courses!.follow(ws, entry, zone(), closed: closed);
    };
}

/// The first class of the business whose money is [money], written by whoever looks: its service stands among the others, and
/// its teacher among [people], linked to the visitor's own member where they give it themselves.
InMemoryFirstClass _demoFirstClass(Ref ref, DemoMoney money, InMemorySessionResources people) => InMemoryFirstClass(
  terms: money.commercialTerms,
  vatRates: () => money.vatRates,
  dropService: (id) => money.services.removeWhere((s) => s.id == id),
  resources: people,
  caller: () async => (
    memberId: (await ref.read(myMemberProvider.future))?.id,
    name: (await ref.read(myProfileProvider.future))?.displayName ?? '',
    allowed: ref.read(myPermissionsProvider).contains(WorkspacePermission.manageServices) &&
        ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions),
  ),
);

/// The desk's customers, what it sells and grants them, and what each person holds.
List<Override> _demoDeskOverrides(DemoMoney Function(Ref ref) money) => [
  // the desk's customers: the ones made at the desk too, each with the classes they came to
  deskCustomersPortProvider.overrideWith((ref) {
    final roster = _demoRosterOf(ref);
    final clients = _demoClientsOf(ref);
    final sold = _demoDeskTasksOf(ref).holdingsOf;
    // who left is not offered for a class, as the server has it
    DeskCustomersPort bookable(DeskCustomersPort all) => DemoBookableCustomers(all, () async => {
      for (final m in await ref.read(workspaceMembersProvider.future))
        if (m.status == MemberStatus.exited) m.id,
    });
    final week = demoClassesOf(money(ref));
    final known = switch (demoStudioHistoryOf(money(ref))) {
      final years? => [for (final c in years.customers) (id: c.id, name: c.name)],
      null when week.workspaceId == demoPracticeSpaceId => demoPracticeClients,
      null => null,
    };
    if (known != null) {
      return bookable(_BookedDeskCustomers(week.book, known, made: () => clients.made,
          rosters: () => roster.sessions, sold: sold, own: (ws) => _demoOwnClients(ref, roster, ws),
          invoiced: (ws) => _demoInvoicedCustomers(ref, clients, sold, ws)));
    }
    return bookable(demoDeskCustomersPort(money(ref).clock(), made: () => clients.made, rosters: () => roster.sessions,
        sold: sold, own: (ws) => _demoOwnClients(ref, roster, ws),
        invoiced: (ws) => _demoInvoicedCustomers(ref, clients, sold, ws)));
  }),
  deskTasksPortProvider.overrideWith((ref) {
    final books = money(ref);
    return _demoDeskStore(ref, books, (ws, {required requestId, required holderId, required product, month}) async {
      final id = await issueDemoPassInvoice(
        books,
        ws,
        requestId: requestId,
        holderId: holderId,
        sold: (
          name: [product.name, ?month].join(' '),
          priceMinor: product.priceMinor,
          currency: product.currency,
          serviceId: product.catalogueItemId ?? '',
        ),
        dueOn: await ref.read(termsDueOnProvider)(ws, holderId, demoDateOf(books.clock())),
      );
      noteDemoPassSale(books, id, counted: product.sessions != null);
      // the server tells an open app of a new invoice; here nobody else does
      ref.invalidate(invoicesProvider);
      return id;
    });
  }),
  // #3633 -- what each person holds in the reference business
  sessionHoldingsPortProvider.overrideWith((ref) {
    return _demoHoldings(_demoDeskTasksOf(ref));
  }),
  ownSubscriptionsPortProvider.overrideWith((ref) {
    final tasks = _demoDeskTasksOf(ref);
    return InMemoryOwnSubscriptions(
      tasks.subscriptions,
      mine: (_) async => switch (await ref.read(myMemberProvider.future)) {
        final me? => tasks.subscriptionsOf(me.id),
        null => const [],
      },
      today: () => demoDateOf(money(ref).clock()),
    );
  }),
];

/// The rooms practitioners reserve in the Demo and what they cost, over one store.
List<Override> _demoRoomOverrides(
  DemoMoney Function(Ref ref) money,
  String? Function(Ref ref) zone,
  DemoRoomRates rates,
) => [
  // the rooms reserved, beside the classes of the same timetable
  sessionRoomReservationPortProvider.overrideWith((ref) => demoRoomHire(
    caller: (ws) {
      final held = ref.read(myPermissionsProvider);
      return (
        manages: held.contains(WorkspacePermission.manageServices),
        reserves: held.contains(WorkspacePermission.reserveRooms),
        practitionerId: demoPractitionerOf(ws, ref.read(myMemberProvider).value?.id),
      );
    },
    now: money(ref).clock,
    wall: (at) => tz.TZDateTime.from(at, workspaceLocationOf(zone(ref) ?? 'UTC')),
    classes: (ws, from, to) => _demoRoomClasses(ref.read(sessionPlanReaderProvider), ws, from, to),
    store: demoRoomsReservedOf(money(ref)),
    hiredOut: (
      terms: (_) => ref.read(roomsHiredOutProvider)
          ? demoHireRules(ref.read(currentWorkspaceProvider).value?.currencyCode ?? 'EUR', zone(ref) ?? 'UTC')
          : null,
      lines: rates,
      finance: (_) => ref.read(myPermissionsProvider).contains(WorkspacePermission.viewFinances),
      kept: _roomsHired[money(ref)] ??= demoStudioHire(money(ref).clock()),
      issue: _roomHireIssuer(money(ref)),
      bills: (_) => ref.read(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
    ),
  )
    // whom the business employs now, as the practitioners' sheets left it
    ..employed = (ws, who, at) => switch (ref.read(practitionerEngagementReaderProvider)) {
      final InMemoryPractitionerEngagements all =>
        _employs(all.held(ws), who, tz.TZDateTime.from(at, workspaceLocationOf(zone(ref) ?? 'UTC'))),
      _ => false,
    }),
  // what those rooms cost, asked of the same store
  sessionRoomHirePortProvider.overrideWith((ref) => switch (ref.watch(sessionRoomReservationPortProvider)) {
    final SessionRoomHirePort hire => hire,
    _ => throw StateError('the Demo keeps the price of a room with its reservation'),
  }),
];

// The Demo's rooms reserved. In Studio Brighton, on the Saturday after next Friday's moved class: Emil holds the Treatment
// room from 9:00 to 12:00 for his own clients, and Dalia holds Studio A from 14:00 to 17:00 for a workshop of the studio;
// on the Monday of that week Studio A is cleaned from 8:00 to 10:00. The Treatment room is open to the practitioners' own
// work, the other rooms are not. Last month Emil hired two rooms: the Treatment room for three hours at 18.00, and, given
// him by the studio, Studio A for two hours at 30.00; both are on the invoice of that month's end
// (demoStudioHire). The other businesses start with nothing reserved. Kept in memory for the session, and made
// only once the studio is opened.

/// The rooms of the Demo's businesses, reserved by [caller] on the clock [now]; [classes] are those already
/// given there, and [store] what was reserved before, when somebody else asks.
@visibleForTesting
InMemorySessionRoomReservations demoRoomReservations({
  required RoomCaller Function(String workspaceId) caller,
  required DateTime Function() now,
  required DateTime Function(DateTime instant) wall,
  Future<List<RoomClass>> Function(String workspaceId, DateTime from, DateTime to)? classes,
  RoomReservationStore? store,
  bool Function(KeptRoomReservation held)? cancelsLate,
}) => InMemorySessionRoomReservations(
  rooms: (ws) async => demoSessionRooms[ws] ?? const [],
  practitioners: (ws) async => {for (final p in _practitioners(ws)) p.id: p.displayName},
  caller: caller,
  now: now,
  wall: wall,
  rules: (roomId) => RoomReserveRules(ownWork: roomId == demoTreatmentRoomId),
  classes: classes,
  store: store,
  cancelsLate: cancelsLate,
  seed: (ws) => ws == demoStudioSpaceId ? _studioRoomsHeld(now()) : const [],
);

/// How a Demo business hires its rooms out: its [terms], none while it does not; the rate cards ([lines]); who may see the
/// finances ([finance]); [kept], the prices so far and whom each practitioner is invoiced as; how an invoice is made at
/// once ([issue]); and who issues invoices ([bills]).
typedef DemoHire = ({
  RoomHireRules? Function(String workspaceId) terms,
  RoomRates lines,
  bool Function(String workspaceId) finance,
  RoomHireStore kept,
  IssueRoomHire? issue,
  bool Function(String workspaceId) bills,
});

/// Invoices a hired room among the other invoices of [money], under the name of the service it is invoiced as.
IssueRoomHire _roomHireIssuer(DemoMoney money) =>
    (ws, {required memberId, required roomId, required terms, required charge, required requestId}) =>
        issueDemoInvoiceLine(
      money,
      ws,
      requestId: requestId,
      memberId: memberId,
      line: (
        description: [
          demoBrightonRoomHire.name,
          for (final room in demoSessionRooms[ws] ?? const <SessionRoom>[]) if (room.id == roomId) room.name,
        ].join(': '),
        minor: charge.amountMinor,
        currency: charge.currency,
        serviceId: demoBrightonRoomHire.id,
      ),
    );

/// Those rooms with what they cost, as [hiredOut] says; whom the business employs, by the engagements the Demo starts with,
/// pays nothing.
@visibleForTesting
InMemorySessionRoomHire demoRoomHire({
  required RoomCaller Function(String workspaceId) caller,
  required DateTime Function() now,
  required DateTime Function(DateTime instant) wall,
  required DemoHire hiredOut,
  Future<List<RoomClass>> Function(String workspaceId, DateTime from, DateTime to)? classes,
  RoomReservationStore? store,
}) {
  late final InMemorySessionRoomHire hire;
  return hire = InMemorySessionRoomHire(
    reservations: demoRoomReservations(
      caller: caller,
      now: now,
      wall: wall,
      classes: classes,
      store: store,
      cancelsLate: (held) => hire.hires(held),
    ),
    store: hiredOut.kept,
    caller: caller,
    finance: hiredOut.finance,
    lines: hiredOut.lines,
    rules: hiredOut.terms,
    now: now,
    issue: hiredOut.issue,
    bills: hiredOut.bills,
    employed: (ws, who, at) => _employs(demoPractitionerEngagements[ws] ?? const [], who, wall(at)),
  );
}

/// Whether one of [engagements] makes the practitioner [who] an employee on [day].
bool _employs(List<PractitionerEngagement> engagements, String who, DateTime day) =>
    engagements.any((e) => e.practitionerId == who && e.kind == EngagementKind.employee && e.runsOn(day));

/// The practitioner the member [memberId] of the Demo business [workspaceId] is; null when they give no sessions there.
String? demoPractitionerOf(String workspaceId, String? memberId) => memberId == null
    ? null
    : _practitioners(workspaceId).where((p) => p.memberId == memberId && !p.retired).firstOrNull?.id;

List<SessionPractitioner> _practitioners(String workspaceId) => demoSessionPractitioners[workspaceId] ?? const [];

/// What Studio Brighton starts with, seen on the day of [now].
List<KeptRoomReservation> _studioRoomsHeld(DateTime now) {
  final saturday = demoStudioMovedSaturday(demoDateOf(now));
  // the hours of the studio's own clock, in Brighton
  final location = workspaceLocationOf(demoStudioZone);
  DateTime at(int days, int hour) =>
      tz.TZDateTime(location, saturday.year, saturday.month, saturday.day + days, hour).toUtc();
  KeptRoomReservation held(
    String id,
    String roomId,
    RoomPurpose purpose,
    ({int day, int from, int until}) time, {
    ({String id, String name})? by,
    String note = '',
  }) => (
    workspaceId: demoStudioSpaceId,
    roomId: roomId,
    details: RoomHoldDetails(
      reservationId: 'demo-room-reservation-$id',
      state: RoomReservationState.reserved,
      purpose: purpose,
      startsAt: at(time.day, time.from),
      endsAt: at(time.day, time.until),
      practitionerId: by?.id,
      practitioner: by?.name ?? '',
      note: note,
    ),
  );
  const emil = (id: 'demo-studio-emil', name: 'Emil Brandt');
  const mondayBefore = DateTime.monday - DateTime.saturday;
  return [
    held('emil', demoTreatmentRoomId, RoomPurpose.ownWork, (day: 0, from: 9, until: 12),
        by: emil),
    held('dalia', demoStudioARoomId, RoomPurpose.business, (day: 0, from: 14, until: 17),
        by: (id: 'demo-studio-dalia', name: 'Dalia Okafor'), note: 'Handstand workshop'),
    held('cleaning', demoStudioARoomId, RoomPurpose.notBookable, (day: mondayBefore, from: 8, until: 10)),
    // last month's, over and invoiced
    ...demoStudioHiredRooms(now),
  ];
}

/// The rooms reserved in one Demo business, by its money: kept while a visitor changes whom they look through.
final _roomsReserved = Expando<RoomReservationStore>('demo rooms reserved');

/// The rooms reserved in the business whose money is [money], as its pages write them.
@visibleForTesting
RoomReservationStore demoRoomsReservedOf(DemoMoney money) => _roomsReserved[money] ??= RoomReservationStore();

/// A room of a business and the time it is held for.
typedef DemoRoomHold = ({String roomId, DateTime startsAt, DateTime endsAt});

/// When the rooms of [workspaceId] are held by a reservation, asked for or made; a cancelled one holds nothing.
Iterable<DemoRoomHold> demoRoomHoldsOf(DemoMoney money, String workspaceId) => [
  for (final r in demoRoomsReservedOf(money).kept)
    if (r.workspaceId == workspaceId && r.details.state != RoomReservationState.cancelled)
      (roomId: r.roomId, startsAt: r.details.startsAt, endsAt: r.details.endsAt),
];

/// What those rooms cost and who is invoiced, kept beside them.
final _roomsHired = Expando<RoomHireStore>('demo rooms hired');

/// The classes of [plan] that take a room of the business between [from] and [to]: one started up to a day before may
/// still be going on.
Future<List<RoomClass>> _demoRoomClasses(
  SessionPlanReader plan,
  String workspaceId,
  DateTime from,
  DateTime to,
) async => [
  for (final s in await plan.sessions(workspaceId, from: from.subtract(_oneDay), to: to))
    if (s.roomId case final roomId? when s.state != PlannedSessionState.cancelled && s.endsAt.isAfter(from))
      (roomId: roomId, startsAt: s.startsAt, endsAt: s.endsAt, appointment: false, people: s.booked),
];

/// Whether the Demo's person books for anyone, as the server decides it from their rights.
bool _booksForAnyone(Ref ref) => _allowsAnyone(ref.read(myPermissionsProvider));

bool _allowsAnyone(Iterable<WorkspacePermission> held) => held.any(
  (p) => p == WorkspacePermission.manageReservations || p == WorkspacePermission.manageServices,
);

/// [booking] with its teachers named as the server names them to the Demo's person, from the practitioners as they are now.
/// The book is kept while the providers that hand it out come and go: it asks their scope, never one of them.
DemoSessionBooking _bookingNamedFor(Ref ref, DemoSessionBooking booking) {
  final scope = ref.container;
  bool anyone() => _allowsAnyone(scope.read(myPermissionsProvider));
  return booking
    ..namesEveryTeacher = anyone
    ..booksForAnyone = anyone
    ..practitionersNow = ((ws) => scope.read(sessionResourceRepositoryProvider).practitioners(ws));
}

/// The desk's sales and grants, in memory.
InMemorySessionDeskTasks _demoDeskTasksOf(Ref ref) => switch (ref.watch(deskTasksPortProvider)) {
  final InMemorySessionDeskTasks t => t,
  _ => throw StateError('the Demo keeps its sales in memory'),
};

/// What pays the places in the classes of [book], in [currency]: the passes of the desk's store. A test's own port keeps
/// none, and the rosters then keep theirs.
InMemoryPlacePayments _demoPlacePayments(
  Ref ref,
  DemoSessionBooking book,
  DemoMoney money,
  String currency,
) => DemoPlacePayments(
  book,
  currency: currency,
  prices: {
    for (final s in money.services)
      if (s.session.offeredAs?.wire == 'class') s.id: s.priceCents,
  },
  held: switch (ref.watch(deskTasksPortProvider)) {
    final InMemorySessionDeskTasks t => t,
    _ => null,
  },
);

/// What the people of one Demo business hold, by its money: kept while a visitor changes whom they look through.
final _deskStores = Expando<DemoDeskStore>('demo desk holdings');

/// Reads the desk of the business that is open, so that [demoDeskHoldingsOf] knows what it sold.
void demoReadDesk(Ref ref) => ref.watch(deskTasksPortProvider);

/// What the people of the Demo business of [money] hold, for whoever joins two of their records; null before the desk was
/// read.
InMemorySessionDeskTasks? demoDeskHoldingsOf(DemoMoney money) => _deskStores[money];

/// The desk's store of a Demo business. It knows which class each use paid for, so that a class cancelled in time gives
/// back its own use, and a pass of the years behind the studio counts once its invoice is paid.
class DemoDeskStore extends InMemorySessionDeskTasks {
  /// With [history] the customers start with what they hold by it.
  DemoDeskStore({
    required super.products,
    required super.invoicesOn,
    required super.invoice,
    required super.today,
    required super.paid,
    DemoStudioHistory? history,
  }) {
    if (history == null) return;
    for (final sale in history.sales) {
      if (!sale.validUntil.isBefore(history.today)) _waiting['demo-held-${sale.id}'] = sale;
    }
    _waiting.removeWhere((_, sale) => history.invoiceOf(sale).paidOn != null);
    for (final b in history.bookings) {
      if (b.used > 0) _uses(b.paidBy, b.held.id, b.customerId, history.today);
    }
    for (final c in history.coming) {
      _uses(c.paidBy, c.held.id, c.customerId, history.today);
    }
    _invoiceOf = {for (final s in _waiting.values) s.id: demoStudioInvoiceIdOf(history.invoiceOf(s).number)};
  }

  /// The passes of the history whose invoice was open, by what is held, and their invoices by sale.
  final _waiting = <String, DemoStudioSale>{};
  Map<String, String> _invoiceOf = const {};

  /// The day each of them was paid since.
  final _paidOn = <String, DateTime>{};

  /// The class each use paid for, by the use's id.
  final _classOf = <String, String>{};

  /// While a class is given back, the only thing held it may come back to.
  String? _only;

  /// The place of [customerId] in the class [sessionId] is paid by [sale]; one that is over on [today] gives nothing back.
  void _uses(DemoStudioSale? sale, String sessionId, String customerId, DateTime today) {
    if (sale == null || sale.validUntil.isBefore(today) || demoStudioKindOf(sale.kind) == null) return;
    placed(demoStudioUseId(sessionId, customerId), sessionId);
  }

  @override
  void placed(String useId, String sessionId) {
    _classOf[useId] = sessionId;
    super.placed(useId, sessionId);
  }

  @override
  List<HeldEntitlement> heldBy(String memberId) => [
    for (final e in super.heldBy(memberId))
      if (_only != null && e.id != _only)
        ...const []
      else if (_waiting[e.id] case final sale? when e.state == HeldState.pending && paid(_invoiceOf[sale.id]!))
        _counting(e, sale)
      else
        e,
  ];

  /// [e] valid from the day its invoice was paid, for as long as it was sold.
  HeldEntitlement _counting(HeldEntitlement e, DemoStudioSale sale) {
    final from = _paidOn[e.id] ??= today();
    final days = demoStudioProductOf(sale.kind).days;
    return HeldEntitlement(id: e.id, kind: e.kind, name: e.name, state: HeldState.active, validFrom: from,
        validUntil: DateTime(from.year, from.month, from.day + days - 1), sessions: e.sessions,
        sessionsLeft: e.sessionsLeft, categoryIds: e.categoryIds, freezes: e.freezes, usedOn: e.usedOn,
        uses: e.uses);
  }

  @override
  PlacePaidBy? takeClass(String memberId, {String? sessionId}) {
    final before = {for (final e in heldBy(memberId)) for (final u in e.uses) u.id};
    final paidBy = super.takeClass(memberId, sessionId: sessionId);
    if (paidBy == null || sessionId == null) return paidBy;
    for (final e in heldBy(memberId)) {
      for (final u in e.uses) {
        if (!before.contains(u.id)) _classOf[u.id] = sessionId;
      }
    }
    return paidBy;
  }

  /// Gives [memberId] back a class still to come that a pass paid for, on the pass that paid for it.
  @override
  void returnClass(String memberId) {
    if (_give(memberId, (session) => upcoming?.call(session, memberId) ?? false)) return;
    super.returnClass(memberId);
  }

  /// Gives [memberId] back the class their place in [sessionId] took, if a pass paid for it.
  void returnFor(String memberId, String sessionId) => _give(memberId, (session) => session == sessionId);

  /// Gives [memberId] back the first use of a class [which] accepts; false when they have none. The store itself looks at
  /// one thing held after the other and would take any use of the first: it is shown the right one alone.
  bool _give(String memberId, bool Function(String sessionId) which) {
    for (final e in heldBy(memberId)) {
      for (final u in e.uses) {
        final session = _classOf[u.id];
        if (session == null || !which(session)) continue;
        final others = upcoming;
        _only = e.id;
        upcoming = (s, _) => s == session;
        super.returnClass(memberId);
        upcoming = others;
        _only = null;
        return true;
      }
    }
    return false;
  }
}

/// The desk's customers of a business that knows its [people] by name, Studio Brighton's of the years behind it and the
/// practice's clients, with what their bookings in [book] say of them now.
class _BookedDeskCustomers extends InMemoryDeskCustomers {
  _BookedDeskCustomers(this.book, this.people, {super.made, super.rosters, super.sold, super.own, super.invoiced})
    : super(const DeskCustomers(scope: DeskCustomerScope.all, customers: []));

  final DemoSessionBooking book;
  final List<({String id, String name})> people;

  /// Each customer with the classes they cancelled late and missed; the last visit is read from the rosters.
  @override
  DeskCustomers get answer => DeskCustomers(
    scope: DeskCustomerScope.all,
    customers: [
      for (final c in people)
        if (book.lapsesOf(c.id) case (:final late, :final missed))
          DeskCustomer(memberId: c.id, name: c.name, holdings: const [], lateCancellations: late, noShows: missed),
    ],
  );

  /// The classes of [memberId] with what became of each, the latest first: the cancelled ones too, which no roster has.
  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async {
    if (await own?.call(workspaceId) != null) return const [];
    if (!book.isWalked) await book.refresh();
    final booked = book.deskBookingsOf(memberId);
    final ids = {for (final b in booked) b.id};
    return [
      ...booked,
      for (final b in await super.bookingsOf(workspaceId, memberId))
        if (!ids.contains(b.id)) b,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }
}

/// The desk's tasks over the holdings of the business whose money is [books], for the person who looks: their rights are
/// asked on every task. A sale writes [invoice], and its pass counts once those books hold it as paid.
InMemorySessionDeskTasks _demoDeskStore(Ref ref, DemoMoney books, PassInvoice invoice) {
  Future<List<SessionProduct>> products(String ws) => ref.read(sessionProductRepositoryProvider).products(ws);
  bool invoicesOn() => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing);
  DateTime today() => demoDateOf(books.clock());
  bool paid(String invoiceId) => _demoInvoicePaid(books, invoiceId);
  bool cancelled(String invoiceId) => _demoInvoiceCancelled(books, invoiceId);
  final history = demoStudioHistoryOf(books);
  var store = _deskStores[books];
  if (store == null) {
    store = _deskStores[books] = DemoDeskStore(
      products: products,
      invoicesOn: invoicesOn,
      invoice: invoice,
      today: today,
      paid: paid,
      history: history,
    );
    if (history == null) {
      demoTodayUses(books.clock()).forEach(store.placed);
    } else {
      demoClassesOf(books).book.passes = store;
    }
  }
  return store
    ..products = products
    ..invoicesOn = invoicesOn
    ..invoice = invoice
    ..cancelled = cancelled
    ..seed = ((memberId, day) => history != null && history.customers.any((c) => c.id == memberId)
        ? demoStudioHeldBy(history, memberId)
        // nobody bought a pass from the practice: its clients hold nothing
        : demoHeldBy(memberId, day, made: demoClassesOf(books).workspaceId == demoPracticeSpaceId || [
            ..._demoClientsRead(ref),
            ..._demoInvoicedPeople(ref, demoClassesOf(books).workspaceId),
          ].any((c) => c.memberId == memberId)))
    // a client of the desk has no subscription to start with: the membership seeded is the Demo's person's
    ..seedSubscriptions = ((memberId, day) => store!.heldBy(memberId).any((e) => e.id == 'demo-held-membership')
        ? demoSessionHoldings(day).subscriptions
        : const [])
    ..rights = (() async => (
      held: await _demoRights(ref),
      passesOn: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionPasses),
    ))
    ..categoryOf = ((sessionId) =>
        _demoCategoryOf(books, demoClassesOf(books).book.sessionOf(sessionId)?.serviceId ?? ''))
    // the rosters read this store in turn: they are asked for when a use is given back, not depended on
    ..upcoming = ((sessionId, memberId) => switch (ref.container.read(sessionRosterPortProvider)) {
      final InMemorySessionRoster r => r.sessions.any((s) => s.sessionId == sessionId &&
          s.startsAt.isAfter(books.clock()) && s.places.any((p) => p.memberId == memberId &&
              (p.state == RosterPlaceState.booked || p.state == RosterPlaceState.held))),
      _ => false,
    });
}

/// The rights of the person who looks, once their membership and their business are read: until then the app knows none.
Future<Set<WorkspacePermission>> _demoRights(Ref ref) async {
  // kept open while they are read: with nobody listening the rights would be dropped, and be none again
  final rights = ref.container.listen(myPermissionsProvider, (_, _) {});
  try {
    // the membership is that of the business open: read after it
    await ref.container.read(currentWorkspaceProvider.future);
    await ref.container.read(myMemberProvider.future);
    return rights.read();
  } finally {
    rights.close();
  }
}

/// Whether the person who looks may see the finances and the people of the business, asked at this moment.
Future<({bool finances, bool people})> demoSightOf(Ref ref) async {
  final rights = await _demoRights(ref);
  return (
    finances: rights.contains(WorkspacePermission.viewFinances),
    people: rights.contains(WorkspacePermission.viewPersonalData),
  );
}

/// The clients made at the desk of the Demo since it started.
List<SessionClient> _demoClientsRead(Ref ref) => switch (ref.read(sessionClientsPortProvider)) {
  final InMemorySessionClients c => c.made,
  _ => const [],
};

/// The customers the business [workspaceId] has on record for its invoices and may book, by the person's name.
List<SessionClient> _demoInvoicedPeople(Ref ref, String workspaceId) {
  final customers = ref.read(billingCustomerRepositoryProvider);
  return [
    if (customers is FakeBillingCustomerRepository)
      for (final p in customers.of(workspaceId))
        if (p.bookablePerson case final name?) SessionClient(memberId: p.subjectId, name: name),
  ];
}

/// Those of [_demoInvoicedPeople] the customers page lists: who holds something ([sold]) or was booked an appointment
/// through [clients]. A place in a class lists them by the roster.
List<SessionClient> _demoInvoicedCustomers(
  Ref ref,
  InMemorySessionClients clients,
  List<DeskHolding> Function(String memberId) sold,
  String workspaceId,
) => [
  for (final c in _demoInvoicedPeople(ref, workspaceId))
    if (sold(c.memberId).isNotEmpty || clients.appointed(c.memberId)) c,
];

/// Those of [_demoInvoicedPeople] the person who looks finds: every one for whoever books for anyone, and for a teacher
/// the ones who are their own clients already. The right to see the directory finds none, as on the server.
Future<List<SessionClient>> _demoCustomersFound(Ref ref, String workspaceId) async {
  final rights = await _demoRights(ref);
  final people = _demoInvoicedPeople(ref, workspaceId);
  if (_booksForAnyone(ref)) return people;
  if (!rights.contains(WorkspacePermission.bookOwnAppointments)) return const [];
  final own = await _demoOwnClients(ref, _demoRosterOf(ref), workspaceId);
  return [for (final c in people) if (own?.people.containsKey(c.memberId) ?? false) c];
}

/// Whether the invoice [id] is cancelled as a whole in [books]: voided, or its credit notes that stand add up to its total.
bool _demoInvoiceCancelled(DemoMoney books, String id) {
  final invoice = books.invoices.where((i) => i.id == id).firstOrNull;
  if (invoice == null) return false;
  if (invoice.isVoided) return true;
  final credited = books.invoices
      .where((n) => n.creditOfInvoiceId == id && !n.isVoided)
      .fold(0, (sum, n) => sum - n.totalCents);
  return credited > 0 && credited >= invoice.totalCents;
}

/// Whether the invoice [id] is paid in [books], as the server asks before a pass counts: by a confirmed payment of its
/// whole amount, with its credit notes, or with the rest given up, on itself or on the collective invoice it was taken
/// into. A part paid leaves it open.
bool _demoInvoicePaid(DemoMoney books, String id) {
  final invoice = books.invoices.where((i) => i.id == id).firstOrNull;
  if (invoice == null) return false;
  final answer = demoPaidAnswer(books, invoice);
  return answer.whole || answer.givenUp;
}

/// The people of the practitioner who looks at [workspaceId], as the server scopes them: those of the classes on
/// [roster] they teach and of their appointments; null for whoever books for anyone, who reads every customer. Whoever
/// has no right to a roster, a check-in or their own appointments is refused.
Future<({Map<String, String> people, bool Function(String sessionId) teaches})?> _demoOwnClients(
  Ref ref,
  InMemorySessionRoster roster,
  String workspaceId,
) async {
  final held = await _demoRights(ref);
  if (_booksForAnyone(ref)) return null;
  if (!held.contains(WorkspacePermission.viewRoster) &&
      !held.contains(WorkspacePermission.checkInSessions) &&
      !held.contains(WorkspacePermission.bookOwnAppointments)) {
    throw demoSessionRefusal(DkCode.dkn01, '');
  }
  final me = demoPractitionerOf(workspaceId, (await ref.read(myMemberProvider.future))?.id);
  final appointed = switch (ref.read(appointmentPortProvider)) {
    final DemoAppointments a when me != null => await a.clientsOf(workspaceId, me),
    _ => const <String>{},
  };
  final names = await ref.read(memberNamesProvider.future);
  return (
    people: {
      for (final id in appointed) id: names[id] ?? '',
      for (final s in roster.sessions)
        if (roster.teaches(s.sessionId))
          for (final p in s.places) p.memberId: p.person,
    },
    teaches: roster.teaches,
  );
}

/// What each person holds and subscribed to, by the desk's store.
InMemorySessionHoldings _demoHoldings(InMemorySessionDeskTasks tasks) =>
    InMemorySessionHoldings((_, memberId) => SessionHoldings(
      entitlements: tasks.heldBy(memberId),
      subscriptions: tasks.subscriptionsOf(memberId),
    ));

/// Reads the classes of the open business that start in `[from, to)`, with what became of their places: from the rosters
/// the desk marks, and from the book for who cancelled or still waited.
Future<List<DemoCountedClass>> Function(DateTime from, DateTime to) demoCountedClassesOf(Ref ref) {
  final roster = _demoRosterOf(ref);
  return (from, to) async {
    final book = roster is DemoSessionRoster ? roster.book : null;
    if (book != null && !book.isWalked) await book.refresh();
    return [
      for (final r in roster.sessions)
        if (!r.startsAt.isBefore(from) &&
            r.startsAt.isBefore(to) &&
            (r.state == RosterSessionState.completed || r.state == RosterSessionState.scheduled))
          _heldClass(r, book),
    ];
  };
}

/// The class of the roster [r]; [book] knows its service by id, and who is not on the roster.
DemoCountedClass _heldClass(SessionRoster r, DemoSessionBooking? book) {
  final off = book?.offRosterOf(r.sessionId);
  final session = book?.sessionOf(r.sessionId);
  int count(RosterPlaceState state) => r.places.where((p) => p.state == state).length;
  return DemoCountedClass(
    id: r.sessionId,
    service: (id: session?.serviceId ?? r.service, name: r.service),
    room: r.room ?? '',
    startsAt: r.startsAt,
    endsAt: r.endsAt,
    teachers: [
      if (r.leaders.isEmpty && r.practitioner.isNotEmpty)
        (id: session?.practitionerId ?? r.practitioner, name: r.practitioner),
      // whoever only organises a class does not give it
      for (final l in r.leaders)
        if (l.role == LeaderRole.teacher) (id: l.practitionerId, name: l.name),
    ],
    offered: r.capacity,
    came: count(RosterPlaceState.attended),
    notCome: count(RosterPlaceState.noShow),
    attendanceOpen: count(RosterPlaceState.booked) + count(RosterPlaceState.held),
    cancelledLate: off?.cancelledLate ?? 0,
    waiting: off?.waiting ?? 0,
    people: {for (final p in r.places) p.memberId, ...?off?.people},
    holders: {for (final p in r.places) p.memberId},
  );
}

/// The Demo's rosters, in memory.
InMemorySessionRoster _demoRosterOf(Ref ref) => switch (ref.watch(sessionRosterPortProvider)) {
  final InMemorySessionRoster r => r,
  _ => throw StateError('the Demo keeps its rosters in memory'),
};

/// The Demo's clients, in memory.
InMemorySessionClients _demoClientsOf(Ref ref) => switch (ref.watch(sessionClientsPortProvider)) {
  final InMemorySessionClients c => c,
  _ => throw StateError('the Demo keeps its clients in memory'),
};

class DemoSessionBooking implements SessionBookingPort, CancelTermsPort {
  /// A book on the clock [now] that holds the classes put into it; [priceOf] is what a service offered as a class costs
  /// now, in minor units (0 for any other service, and without it).
  DemoSessionBooking(DateTime Function() now, {int Function(String serviceId)? priceOf})
    : _now = now, _priceOf = priceOf ?? ((_) => 0), _week = null;

  /// The book of the classes of [week], which follows its timetable.
  DemoSessionBooking.of(DemoClassWeek week)
    : _now = week.clock, _priceOf = ((id) => _demoPriceOf(week.money, id)), _week = week {
    _startCourses(week.money, this, _now);
  }

  /// The classes it follows; null keeps the ones put into it.
  final DemoClassWeek? _week;

  /// The same, for whoever changes the timetable behind the book.
  @visibleForTesting
  DemoClassWeek? get week => _week;

  /// The clock of the book.
  DateTime now() => _now();

  /// The zone whose clocks the business shows; null for a book without a timetable.
  tz.Location? get zone => _week?.zone;

  /// The sessions the timetable made, and those of them it told the timetable somebody booked.
  final Set<String> _walked = {}, _told = {};

  /// The places as the desk last kept them, by session.
  final Map<String, List<RosterPlace>> _kept = {};
  Future<void>? _refreshing;

  /// Follows the timetable as it is now: a session keeps who booked it, one no longer held is not offered, and its
  /// bookings are cancelled.
  Future<void> refresh() => _week == null
      ? Future.value()
      : _refreshing ??= _follow().whenComplete(() => _refreshing = null);

  Future<void> _follow() async {
    final week = _week!;
    _hold(week, await week.classes());
  }

  /// Whether its classes are there: the timetable was walked, or nobody but the reader puts any.
  bool get isWalked => _week == null || _walked.isNotEmpty;

  /// The classes the Demo starts with, at once, for a reader who cannot wait for the first walk; the walk follows.
  void startNow() {
    if (_week case final week? when _walked.isEmpty) _hold(week, week.starting());
    unawaited(refresh());
  }

  /// The places taken and the people waiting when the Demo starts, by session.
  late final _starting = {
    ...demoClassPlaces(_week!.workspaceId, demoDateOf(_now()), _now()),
    ..._ahead,
  };

  /// The places taken and the people waiting in the coming classes of the studio, by session.
  final Map<String, ({int taken, int waiting})> _ahead = {};

  /// What pays for the classes people book here; null where a booking takes nothing from what they hold.
  DemoDeskStore? passes;

  /// What paid the places booked since the Demo started, by booking.
  final Map<String, PlacePayment> _payments = {};

  /// The rows of [_bookings] by session, as far as they were counted: a booking changes, and none is taken off.
  final Map<String, List<int>> _onSession = {};
  int _counted = 0;

  /// The bookings of [sessionId], by where they stand among [_bookings].
  List<int> _rowsOf(String sessionId) {
    for (; _counted < _bookings.length; _counted++) {
      (_onSession[_bookings[_counted].booking.sessionId] ??= []).add(_counted);
    }
    return _onSession[sessionId] ?? const [];
  }

  /// Who asked for a full class of the years behind the business and never got a place, by session.
  late final Map<String, List<String>> _inVain = () {
    final out = <String, List<String>>{};
    for (final w in _week?.history?.waits ?? const <DemoStudioWait>[]) {
      if (!w.placed) (out[w.held.id] ??= []).add(w.customerId);
    }
    return out;
  }();

  /// Who waits for a place in [sessionId]: first whoever a freed one is offered to, then the line in its order.
  List<RosterWaiting> waitingOn(String sessionId, {required String Function(String memberId) nameOf}) => [
    for (final row in _rowsOf(sessionId))
      if (_bookings[row] case (:final memberId, :final booking)
          when booking.state == SessionBookingState.waiting || booking.state == SessionBookingState.offered)
        RosterWaiting(bookingId: booking.id, memberId: memberId, person: nameOf(memberId),
            position: booking.waitingPosition, offeredUntil: booking.offeredUntil),
  ]..sort((a, b) => (a.position ?? 0).compareTo(b.position ?? 0));

  /// Who has to do with [sessionId] and is not on its roster: how many cancelled late, how many wait, and their ids.
  ({int cancelledLate, int waiting, Set<String> people}) offRosterOf(String sessionId) {
    var late = 0, waiting = 0;
    final people = <String>{};
    for (final row in _rowsOf(sessionId)) {
      final (:memberId, :booking) = _bookings[row];
      final cancelled = booking.state == SessionBookingState.cancelled && booking.cancelledLate;
      final waits = booking.state == SessionBookingState.waiting;
      if (cancelled) late++;
      if (waits) waiting++;
      if (cancelled || waits) people.add(memberId);
    }
    final inVain = _inVain[sessionId] ?? const <String>[];
    return (cancelledLate: late, waiting: waiting + inVain.length, people: people..addAll(inVain));
  }

  /// Puts the years behind the business of [week] into the book: its classes, who had a place in each and what became of
  /// it, then who has booked the coming ones.
  void _startYears(DemoClassWeek week) {
    final years = week.history;
    if (years == null) return;
    final names = {for (final c in years.customers) c.id: c.name};
    final starts = <String, BookableSession>{};
    for (final s in week.past()) {
      _sessions.add(s);
      starts[s.id] = s;
      _kept[s.id] = [];
    }
    PlacePayment paidWith(DemoStudioSale? sale, String serviceId) => PlacePayment(
      currency: week.money.standaloneInvoiceCommands.currency,
      openMinor: sale == null ? _priceOf(serviceId) : null,
      paidBy: switch (sale?.kind) {
        null => null,
        DemoStudioSaleKind.single => PlacePaidBy(PlacePaidKind.invoice, number: years.invoiceOf(sale!).number),
        DemoStudioSaleKind.membership => const PlacePaidBy(PlacePaidKind.membership),
        final kind => PlacePaidBy(
          kind == DemoStudioSaleKind.trial ? PlacePaidKind.trial : PlacePaidKind.pass,
          left: sale!.validUntil.isBefore(years.today) ? null : years.leftToBook(sale),
        ),
      },
    );
    for (final b in years.bookings) {
      final s = starts[b.held.id];
      if (s == null) continue;
      final came = b.outcome == DemoStudioOutcome.came;
      final id = demoStudioPlaceId(s.id, b.customerId);
      _bookings.add((
        memberId: b.customerId,
        booking: MySessionBooking(
          id: id,
          sessionId: s.id,
          state: switch (b.outcome) {
            DemoStudioOutcome.came => SessionBookingState.attended,
            DemoStudioOutcome.missed => SessionBookingState.noShow,
            _ => SessionBookingState.cancelled,
          },
          cancelDeadline: s.startsAt.subtract(const Duration(hours: demoSessionCancelHours)),
          cancelledLate: b.outcome == DemoStudioOutcome.cancelledLate,
        ),
      ));
      // a roster has the places that were kept: whoever cancelled is not on it
      if (b.outcome.isCancelled) continue;
      _kept[s.id]!.add(RosterPlace(
        bookingId: id,
        memberId: b.customerId,
        person: names[b.customerId]!,
        state: came ? RosterPlaceState.attended : RosterPlaceState.noShow,
        checkedInAt: came ? s.startsAt.subtract(_cameBefore) : null,
        payment: paidWith(b.paidBy, s.serviceId),
      ));
    }
    for (final c in years.coming) {
      final id = demoStudioPlaceId(c.held.id, c.customerId);
      final day = c.held.day;
      final starts = tz.TZDateTime(week.zone, day.year, day.month, day.day, 0, c.held.startMinute).toUtc();
      _bookings.add((
        memberId: c.customerId,
        booking: MySessionBooking(
          id: id,
          sessionId: c.held.id,
          state: c.waiting == null ? SessionBookingState.booked : SessionBookingState.waiting,
          waitingPosition: c.waiting,
          cancelDeadline: starts.subtract(const Duration(hours: demoSessionCancelHours)),
        ),
      ));
      final places = _kept[c.held.id] ??= [];
      if (c.waiting == null) {
        places.add(RosterPlace(bookingId: id, memberId: c.customerId, person: names[c.customerId]!,
            state: RosterPlaceState.booked, payment: paidWith(c.paidBy, c.held.serviceId)));
      }
      _ahead[c.held.id] = (taken: places.length, waiting: c.waiting ?? 0);
    }
  }

  /// The places the desk or the Demo keeps for [sessionId]; null for a class nobody named anybody in.
  List<RosterPlace>? keptPlacesOf(String sessionId) => _kept[sessionId];

  /// How often [memberId] cancelled late, and how often they did not come.
  ({int late, int missed}) lapsesOf(String memberId) {
    if (!isWalked) startNow(); // the table may be the first page opened
    var late = 0, missed = 0;
    for (final b in _bookings) {
      if (b.memberId != memberId) continue;
      if (b.booking.state == SessionBookingState.noShow) missed++;
      if (b.booking.state == SessionBookingState.cancelled && b.booking.cancelledLate) late++;
    }
    return (late: late, missed: missed);
  }

  /// The bookings of [memberId] in classes that lie ahead, by id: what goes with them when two records are joined.
  List<String> bookingsAheadOf(String memberId) => [
    for (final b in _bookings)
      if (b.memberId == memberId && _holdsPlace(b.booking.state))
        if (_sessions.byId(b.booking.sessionId)?.startsAt.isAfter(_now()) ?? false) b.booking.id,
  ];

  /// Whether a booking in [state] still waits for its class.
  static bool _holdsPlace(SessionBookingState state) => const {
    SessionBookingState.booked, SessionBookingState.waiting, SessionBookingState.offered, SessionBookingState.held,
  }.contains(state);

  /// The classes ahead that [one] and [other] both hold a booking in.
  bool bothBooked(String one, String other) {
    Set<String> of(String id) {
      final ahead = bookingsAheadOf(id).toSet();
      return {for (final b in _bookings) if (ahead.contains(b.booking.id)) b.booking.sessionId};
    }

    return of(one).intersection(of(other)).isNotEmpty;
  }

  /// How many classes of before stand with [memberId].
  int pastClassesOf(String memberId) => _bookings
      .where((b) => b.memberId == memberId && !(_sessions.byId(b.booking.sessionId)?.startsAt.isAfter(_now()) ?? true))
      .length;

  /// Writes the booking [id] for [memberId], named [person], who holds it from now on, on the lists of the desk too.
  void moveBooking(String id, String memberId, String person) {
    for (final (i, b) in _bookings.indexed) {
      if (b.booking.id != id) continue;
      _bookings[i] = (memberId: memberId, booking: b.booking);
      final sessionId = b.booking.sessionId;
      if (_kept[sessionId] case final places?) {
        _kept[sessionId] = demoPlacesHeldBy(places, id, memberId: memberId, person: person);
      }
      courses?.placeMoved(sessionId, id, memberId: memberId, person: person);
    }
  }

  /// How the booking [id] stands: its state and its class.
  String bookingStands(String id) {
    final b = _bookings.where((b) => b.booking.id == id).firstOrNull?.booking;
    return b == null ? '' : '${b.state.name} ${b.sessionId}';
  }

  /// The classes [memberId] booked, as the desk's page of a customer lists them; one they wait for is not a visit yet.
  List<DeskCustomerBooking> deskBookingsOf(String memberId) => [
    for (final b in _bookings)
      if (b.memberId == memberId && b.booking.state != SessionBookingState.waiting)
        if (_sessions.byId(b.booking.sessionId) case final s?)
          DeskCustomerBooking(
            id: b.booking.id,
            startsAt: s.startsAt,
            service: s.serviceName,
            state: _onRoster(b.booking.state) ?? RosterPlaceState.unknown,
            cancelled: b.booking.state == SessionBookingState.cancelled,
            cancelledLate: b.booking.cancelledLate,
          ),
  ];

  /// How the roster says [state]; null for a booking that has no place there.
  static RosterPlaceState? _onRoster(SessionBookingState state) => switch (state) {
    SessionBookingState.booked => RosterPlaceState.booked,
    SessionBookingState.held => RosterPlaceState.held,
    SessionBookingState.attended => RosterPlaceState.attended,
    SessionBookingState.noShow => RosterPlaceState.noShow,
    _ => null,
  };

  /// What pays the place of [memberId] in [s]: a class of what they hold, else it is open.
  PlacePayment? _paymentOf(BookableSession s, String memberId) {
    final store = passes;
    if (store == null || s.appointment || s.courseSeriesId != null) return null;
    final currency = _week!.money.standaloneInvoiceCommands.currency;
    final price = _priceOf(s.serviceId);
    if (price == 0) return PlacePayment(currency: currency);
    final paid = demoClassesOutsidePasses.contains(s.serviceId) ? null : store.takeClass(memberId, sessionId: s.id);
    return PlacePayment(currency: currency, openMinor: paid == null ? price : null, paidBy: paid);
  }

  /// Gives the place that came free in [sessionId] to whoever waits longest, if the Demo knows who does; the others move
  /// up in the list.
  void _giveOn(String sessionId) {
    final waiting = [
      for (final i in _rowsOf(sessionId))
        if (_bookings[i].booking.state == SessionBookingState.waiting) i,
    ]..sort((a, b) => (_bookings[a].booking.waitingPosition ?? 0).compareTo(_bookings[b].booking.waitingPosition ?? 0));
    for (final (n, i) in waiting.indexed) {
      final (:booking, :memberId) = _bookings[i];
      _bookings[i] = (memberId: memberId, booking: MySessionBooking(id: booking.id, sessionId: sessionId,
          state: n == 0 ? SessionBookingState.booked : SessionBookingState.waiting,
          waitingPosition: n == 0 ? null : n, cancelDeadline: booking.cancelDeadline));
      if (n > 0) continue;
      if (_paymentOf(_sessions.byId(sessionId)!, memberId) case final paid?) _payments[booking.id] = paid;
    }
  }

  /// The last hour to cancel [s] follows it to another day or time.
  void _followTime(BookableSession s) {
    final deadline = s.startsAt.subtract(const Duration(hours: demoSessionCancelHours));
    for (final i in _rowsOf(s.id)) {
      final (:booking, :memberId) = _bookings[i];
      _bookings[i] = (memberId: memberId, booking: MySessionBooking(id: booking.id, sessionId: s.id,
          state: booking.state, waitingPosition: booking.waitingPosition, offeredUntil: booking.offeredUntil,
          cancelDeadline: deadline, cancelledLate: booking.cancelledLate));
    }
  }

  /// Holds [classes], those of [week] as they are now, and lets go the ones no longer among them.
  void _hold(DemoClassWeek week, List<({BookableSession session, bool off})> classes) {
    if (_walked.isEmpty && week.workspaceId == demoFirstSpaceId) {
      _kept.addAll(demoTodayPlaces(_now(), currency: week.money.standaloneInvoiceCommands.currency));
    }
    final first = _walked.isEmpty;
    if (first) _startYears(week);
    final gone = {..._walked};
    for (final (:session, :off) in classes) {
      gone.remove(session.id);
      final before = _sessions.byId(session.id);
      final start = _starting[session.id] ?? (taken: 0, waiting: 0);
      final placed = session.withPlaces(
        taken: before?.taken ?? start.taken,
        waiting: before?.waiting ?? start.waiting,
        priced: before?.priced ?? _priceOf(session.serviceId) > 0,
      );
      put(before == null ? placed : _joinedBy(placed, before.join));
      if (before == null || before.startsAt != session.startsAt) _followTime(session);
      off ? _callOff(session.id) : calledOff.remove(session.id);
      _walked.add(session.id);
    }
    if (first) _bookBeforeTheVisit(week);
    gone.forEach(_callOff);
    _tellBooked(week);
  }

  /// Writes the bookings people have when the Demo starts, as soon as their classes are there: every state once for each
  /// person the visitor may look as, whoever looks first, and the ones under other people's names.
  void _bookBeforeTheVisit(DemoClassWeek week) {
    final today = demoDateOf(_now());
    for (final (n, person) in demoPeopleWithClasses.indexed) {
      demoHeldClasses(week.workspaceId, today, waitsAt: n + 1).forEach((h) => had(person, h));
    }
    for (final MapEntry(key: person, value: c) in demoBookedByName(week.workspaceId, today).entries) {
      had(person, (sessionId: c.sessionId, state: SessionBookingState.booked, position: null, late: false),
          id: 'booking-$person');
    }
  }

  /// [memberId] has the booking [h] from before the visit, under [id] or the next number; nothing where the class is not held.
  @visibleForTesting
  void had(String memberId, DemoHeldClass h, {String? id}) {
    final s = _sessions.byId(h.sessionId);
    if (s == null) return;
    _bookings.add((
      memberId: memberId,
      booking: MySessionBooking(
        id: id ?? _bookings.nextId('booking'),
        sessionId: h.sessionId,
        state: h.state,
        waitingPosition: h.position,
        cancelDeadline: s.startsAt.subtract(const Duration(hours: demoSessionCancelHours)),
        cancelledLate: h.late,
      ),
    ));
  }

  /// The business no longer holds [sessionId]: who had a place or waited has it no more.
  void _callOff(String sessionId) {
    if (!calledOff.add(sessionId)) return;
    for (final (i, b) in [..._bookings].indexed) {
      if (b.booking.sessionId == sessionId && b.booking.state != SessionBookingState.cancelled) {
        _bookings[i] = (memberId: b.memberId, booking: _restated(b.booking, SessionBookingState.cancelled));
        passes?.returnFor(b.memberId, sessionId);
      }
    }
  }

  /// Tells the timetable of [week] which dates somebody booked; the people of a date it let go have no place any more.
  void _tellBooked(DemoClassWeek week) {
    for (final id in _walked) {
      final at = id.lastIndexOf('@');
      final (entry, date) = (id.substring(0, at), DateTime.parse(id.substring(at + 1)));
      final booked = week.timetable.booked[entry] ??= {};
      final s = _sessions.byId(id)!;
      if (_told.contains(id) && !booked.contains(date)) {
        _told.remove(id);
        put(s.withPlaces(taken: 0, waiting: 0));
      } else if (s.taken > 0 && !calledOff.contains(id)) {
        booked.add(date);
        _told.add(id);
      } else if (_told.remove(id)) {
        booked.remove(date);
      }
    }
  }

  /// [b] in [state], with nothing else changed but its place in the waiting list, which is over.
  static MySessionBooking _restated(MySessionBooking b, SessionBookingState state) =>
      MySessionBooking(id: b.id, sessionId: b.sessionId, state: state, cancelDeadline: b.cancelDeadline);

  /// The sessions the business holds, the ones called off left out.
  Iterable<BookableSession> get offered => _sessions.where((s) => !calledOff.contains(s.id));

  /// Whether the business holds the session [id].
  bool isOffered(String id) => _sessions.byId(id) != null && !calledOff.contains(id);

  /// Who has a place on [s]: whoever the desk or the Demo names, then who booked, named by [nameOf], then the regulars,
  /// up to the places taken.
  List<RosterPlace> placesOf(BookableSession s, {required String currency, required String Function(String) nameOf}) {
    final kept = _kept[s.id] ?? const <RosterPlace>[];
    final payment = PlacePayment(currency: currency);
    final booked = {for (final i in _rowsOf(s.id)) _bookings[i].booking.id: _bookings[i]};
    final named = [
      for (final p in kept)
        // a place given back in the app is given back here
        if (booked[p.bookingId]?.booking.state case final state when state != SessionBookingState.cancelled)
          // checked in from the app, they are so on the roster
          if (state == null ? null : _onRoster(state) case final now? when now != p.state)
            RosterPlace(bookingId: p.bookingId, memberId: p.memberId, person: p.person, payment: p.payment, state: now)
          else
            p,
      for (final b in booked.values)
        if (b.booking.state.holdsPlace && !kept.any((p) => p.bookingId == b.booking.id))
          RosterPlace(
            bookingId: b.booking.id, memberId: b.memberId, person: nameOf(b.memberId),
            payment: _payments[b.booking.id] ?? payment,
            state: b.booking.state == SessionBookingState.attended
                ? RosterPlaceState.attended
                : RosterPlaceState.booked,
          ),
    ];
    final regulars = s.serviceId == demoInversionsServiceId
        ? const {demoStudioInversionsMember: 'Ellie Hughes'}
        : demoClassRegulars;
    if (s.appointment) return [for (final p in named) p.withPayment(_appointmentOwes(s, p, currency: currency))];
    return [
      ...named,
      if (!_kept.containsKey(s.id))
        for (final r in regulars.entries.take(s.taken > named.length ? s.taken - named.length : 0))
          RosterPlace(bookingId: '${s.id}-${r.key}', memberId: r.key, person: r.value, payment: payment,
              state: RosterPlaceState.booked),
    ];
  }

  /// Whether the deposit of a booking collects its price on its own way. The Demo sets it where deposits are taken.
  bool Function(String bookingId) depositCollects = (_) => false;

  /// What the service of the appointment [s] costs; without a week, what the book was told it costs.
  int _agreedPriceOf(BookableSession s) => switch (_week) {
    final week? => week.money.services.where((v) => v.id == s.serviceId).firstOrNull?.priceCents ?? 0,
    null => _priceOf(s.serviceId),
  };

  /// What cancelling an appointment does to the money. The Demo sets it where deposits are taken.
  Future<CancelTerms> Function(String workspaceId, String bookingId, {required bool late, required int price})
  cancelTermsNow = (_, _, {required late, required price}) async => CancelTerms(late: late);

  @override
  Future<CancelTerms> cancelTerms(String workspaceId, {required String bookingId}) async {
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) throw _refused(DkCode.dko09, 'unknown');
    final booking = _bookings[i].booking;
    final session = _of(booking.sessionId);
    final late = booking.lateAt(_now());
    if (!session.appointment) return CancelTerms(late: late);
    return cancelTermsNow(workspaceId, bookingId, late: late, price: _agreedPriceOf(session));
  }

  /// What [place] of the appointment [s] owes, as the server decides it: its price once it was attended or missed, unless
  /// a deposit collects it or it is settled. The server's first day of this charge is left out: it spares what a business
  /// settled by other means before, and the Demo has no such appointments.
  PlacePayment _appointmentOwes(BookableSession s, RosterPlace place, {required String currency}) {
    if (place.payment case final paid? when paid.paidBy != null) return paid;
    final price = _agreedPriceOf(s);
    final marked = place.state == RosterPlaceState.attended || place.state == RosterPlaceState.noShow;
    return PlacePayment(
      currency: currency,
      openMinor: marked && price > 0 && !depositCollects(place.bookingId) ? price : null,
    );
  }

  /// The late cancellations of the appointment [s] that cost its price, each settled one with what settled it.
  List<CourseOwed> lateOwedOf(BookableSession s, {required String currency, required String Function(String) nameOf}) {
    final price = _agreedPriceOf(s);
    if (!s.appointment || price <= 0) return const [];
    return [
      for (final i in _rowsOf(s.id))
        if (_bookings[i] case (:final booking, :final memberId)
            when booking.state == SessionBookingState.cancelled &&
                booking.cancelledLate &&
                !depositCollects(booking.id))
          CourseOwed(
            bookingId: booking.id, memberId: memberId, person: nameOf(memberId),
            payment: _payments[booking.id] ?? PlacePayment(currency: currency, openMinor: price),
          ),
    ];
  }

  /// Keeps the places of [roster] as the desk changed them, counted in the places taken.
  void keepPlaces(SessionRoster roster) {
    final s = _sessions.byId(roster.sessionId);
    if (s == null) return;
    _kept[s.id] = roster.places;
    // a late cancellation settled at the desk keeps what settled it
    for (final o in roster.courseOwed) {
      if (o.lateAppointment && o.payment.paidBy != null) _payments[o.bookingId] = o.payment;
    }
    final states = {for (final p in roster.places) p.bookingId: p.state};
    var freed = 0;
    for (final i in _rowsOf(s.id)) {
      final (:booking, :memberId) = _bookings[i];
      final now = states[booking.id];
      if (now == null && booking.state.holdsPlace) {
        // taken off the roster: cancelled at the desk
        freed++;
        _bookings[i] = (memberId: memberId, booking: _restated(booking, SessionBookingState.cancelled));
      } else if (now != null && now != _onRoster(booking.state)) {
        _bookings[i] = (memberId: memberId, booking: _restated(booking, switch (now) {
          RosterPlaceState.attended => SessionBookingState.attended,
          RosterPlaceState.noShow => SessionBookingState.noShow,
          _ => SessionBookingState.booked,
        }));
      }
    }
    final given = freed < s.waiting ? freed : s.waiting;
    put(s.withPlaces(taken: roster.places.length + given, waiting: s.waiting - given));
    for (var n = 0; n < given; n++) {
      _giveOn(s.id);
    }
  }

  /// The classes joined on request, in order.
  List<BookableSession> get onRequest =>
      [for (final s in offered) if (s.join == SessionJoinMode.request) s]
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  final DateTime Function() _now;
  final int Function(String serviceId) _priceOf;
  final DemoTable<BookableSession> _sessions = DemoTable((s) => s.id);
  final DemoTable<({MySessionBooking booking, String memberId})> _bookings =
      DemoTable((b) => b.booking.id);
  final Map<String, SessionBookingAnswer> _answers = {};

  /// #3639 -- the classes the business called off: no longer offered nor bookable, kept for the bookings they had.
  final Set<String> calledOff = {};

  /// [s] as the server prices a class (session_prices_follow): still to come and with nobody booked or waiting, it costs
  /// what its service costs now; any other keeps what it was made or booked at. A course and an appointment never follow.
  BookableSession _following(BookableSession s) {
    final open = s.taken == 0 && s.waiting == 0 && s.startsAt.isAfter(_now());
    if (!open || s.appointment || s.courseSeriesId != null) return s;
    final priced = _priceOf(s.serviceId) > 0;
    if (priced == s.priced) return s;
    final now = s.withPlaces(taken: s.taken, waiting: s.waiting, priced: priced);
    put(now);
    return now;
  }

  BookableSession _of(String sessionId) => switch (_sessions.byId(sessionId)) {
    final s? => _following(s),
    null => throw _refused(DkCode.dko08, SessionBookingRefusal.notBookable.wire),
  };

  /// #3637 -- also the session of one an appointment of the Demo is booked in ([DemoAppointments]).
  void put(BookableSession s) => _sessions.upsert(s);

  /// The session [id], as it is drawn now; null when there is none.
  BookableSession? sessionOf(String id) => _sessions.byId(id);

  /// Takes the session [id] off, one nobody booked.
  void remove(String id) => _sessions.removeWhere((s) => s.id == id);

  /// The courses among these sessions, which are booked whole.
  DemoSessionCourses? courses;

  /// Whether who books may book for anyone, as the desk may; null: nobody may.
  bool Function()? booksForAnyone;

  /// [memberId] has the place [bookingId] on [s], a date of a course; one they have there already stays as it is.
  void placed(BookableSession s, {required String bookingId, required String memberId}) {
    if (_bookings.byId(bookingId) != null) return;
    _bookings.add((
      memberId: memberId,
      booking: MySessionBooking(
        id: bookingId,
        sessionId: s.id,
        state: SessionBookingState.booked,
        cancelDeadline: s.startsAt.subtract(const Duration(hours: demoSessionCancelHours)),
      ),
    ));
  }

  /// The place [bookingId] on a date of a course was given up with it; nothing for a place only the rosters know.
  void gaveUp(String bookingId, {required bool late}) {
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) return;
    final (:booking, :memberId) = _bookings[i];
    _bookings[i] = (
      memberId: memberId,
      booking: MySessionBooking(
        id: booking.id,
        sessionId: booking.sessionId,
        state: SessionBookingState.cancelled,
        cancelDeadline: booking.cancelDeadline,
        cancelledLate: late,
      ),
    );
  }

  /// #3637 -- an appointment's booking held for its deposit, then booked once it is paid or cancelled once its hold ends.
  void restate(String bookingId, SessionBookingState state) {
    final i = _bookings.indexOfId(bookingId);
    final (:booking, :memberId) = _bookings[i];
    _bookings[i] = (memberId: memberId, booking: MySessionBooking(id: booking.id, sessionId: booking.sessionId,
        state: state, cancelDeadline: booking.cancelDeadline));
    // nobody has the appointment any more: it is not one of those that lie ahead
    if (state != SessionBookingState.cancelled) return;
    if (_sessions.byId(booking.sessionId) case final s? when s.appointment) put(s.withPlaces(taken: 0, waiting: 0));
  }

  /// #3636 -- [memberId]'s classes as `calendar_items` answers them: the ones booked, waited for, offered or held,
  /// never a cancelled one.
  List<CalendarItem> calendarOf(String memberId) {
    return [
      for (final b in _bookings)
        if (b.memberId == memberId && b.booking.state != SessionBookingState.cancelled)
          if (_sessions.byId(b.booking.sessionId) case final s?)
            CalendarItem(
              kind: CalendarKind.session,
              id: b.booking.id,
              at: s.startsAt,
              until: s.endsAt,
              memberId: memberId,
              title: s.serviceName,
              status: b.booking.state.wire,
              link: SessionLink(s.id),
            ),
    ];
  }

  /// #3634 -- [memberId]'s bookings as `my_sessions_page_v1` answers them in the business [workspaceId] named
  /// [workspaceName]: every state, the check-in open as the server opens it for a check-in from Me.
  List<MySessionItem> mineOf(String memberId, {required String workspaceId, required String workspaceName}) {
    final now = _now();
    final people = demoSessionPractitioners[workspaceId] ?? const <SessionPractitioner>[];
    List<SessionLeader> leadersOf(BookableSession s) =>
        demoNamedLeaders(s.leaders, people, everyone: namesEveryTeacher?.call() ?? false);
    // the lead by name to whoever books for anybody, and to a member when they agreed to be shown
    String leadOf(BookableSession s) =>
        demoNamedLeaders([SessionLeader(s.practitionerId)], people, everyone: namesEveryTeacher?.call() ?? false)
            .firstOrNull
            ?.name ??
        '';
    return [
      for (final b in _bookings)
        if (b.memberId == memberId)
          if (_sessions.byId(b.booking.sessionId) case final s?)
            MySessionItem(
              id: b.booking.id,
              workspaceId: workspaceId,
              workspaceName: workspaceName,
              sessionId: s.id,
              serviceId: s.id,
              serviceName: s.serviceName,
              practitionerName: leadOf(s),
              leaders: leadersOf(s),
              roomName: s.roomName,
              startsAt: s.startsAt,
              endsAt: s.endsAt,
              state: b.booking.state,
              stateWire: b.booking.state.wire,
              memberId: memberId,
              canCheckIn:
                  (b.booking.state == SessionBookingState.booked || b.booking.state == SessionBookingState.held) &&
                  !now.isBefore(s.startsAt.subtract(const Duration(minutes: demoSelfCheckInMinutes))) &&
                  now.isBefore(s.endsAt),
              waitingPosition: b.booking.waitingPosition,
              offeredUntil: b.booking.offeredUntil,
              cancelDeadline: b.booking.cancelDeadline,
            ),
    ];
  }

  @override
  Future<List<BookableSession>> upcoming(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    await refresh();
    return [
    for (final s in [
      ..._sessions,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
      if (!s.startsAt.isBefore(from) && s.startsAt.isBefore(to) && !calledOff.contains(s.id)) _following(s),
    ];
  }

  /// Whether the reader is told every teacher's name, as the desk is; null names only those who agreed.
  bool Function()? namesEveryTeacher;

  /// The practitioners as they were changed since; null reads the ones the Demo starts with.
  Future<List<SessionPractitioner>> Function(String workspaceId)? practitionersNow;

  /// As `session_teachers_v1`: the reference business's practitioners in use, every one for the desk, and for anybody
  /// else those who agreed to be shown.
  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async => {
    for (final p in await practitionersNow?.call(workspaceId) ??
        demoSessionPractitioners[workspaceId] ??
        const <SessionPractitioner>[])
      if (!p.retired && (p.publicConsent || (namesEveryTeacher?.call() ?? false)))
        p.id: SessionTeacher(name: p.displayName, agreed: p.publicConsent),
  };

  @override
  Future<List<MySessionBooking>> bookingsOf(
    String workspaceId,
    String memberId,
  ) async {
    await refresh();
    return [
      for (final b in _bookings.reversed)
        if (b.memberId == memberId) b.booking,
    ];
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) async {
    await refresh();
    if (_answers[requestId] case final a?) return replayed(a);
    if (calledOff.contains(sessionId)) throw _refused(DkCode.dko08, SessionBookingRefusal.notBookable.wire);
    final s = _of(sessionId);
    if (courses?.refusalOf(s) case final refused?) throw refused;
    final mine = _bookings
        .where(
          (b) => b.memberId == memberId && b.booking.sessionId == sessionId,
        )
        .map((b) => b.booking);
    if (mine.any(
      (b) => b.state.holdsPlace || b.state == SessionBookingState.waiting,
    )) {
      throw _refused(DkCode.dko08, SessionBookingRefusal.clash.wire);
    }
    final full = s.placesLeft == 0;
    final booking = MySessionBooking(
      id: _bookings.nextId('booking'),
      sessionId: sessionId,
      state: full ? SessionBookingState.waiting : SessionBookingState.booked,
      waitingPosition: full ? s.waiting + 1 : null,
      cancelDeadline: s.startsAt.subtract(const Duration(hours: demoSessionCancelHours)),
    );
    _bookings.add((memberId: memberId, booking: booking));
    put(
      full
          ? s.withPlaces(taken: s.taken, waiting: s.waiting + 1)
          : s.withPlaces(taken: s.taken + 1, waiting: s.waiting),
    );
    if (!full) {
      if (_paymentOf(s, memberId) case final paid?) _payments[booking.id] = paid;
    }
    if (!full) courses?.bookedAlone(sessionId, bookingId: booking.id, memberId: memberId);
    return _answers[requestId] = SessionBookingAnswer(
      bookingId: booking.id,
      state: booking.state,
      waitingPosition: booking.waitingPosition,
      cancelDeadline: booking.cancelDeadline,
    );
  }

  @override
  Future<SessionBookingAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async {
    if (_answers[requestId] case final a?) return replayed(a);
    if (!isWalked) await refresh();
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) throw _refused(DkCode.dko09, 'unknown');
    final (:booking, :memberId) = _bookings[i];
    // as the server: a marked place keeps its record, and a class that has begun is no longer the person's to cancel
    if (booking.state == SessionBookingState.attended || booking.state == SessionBookingState.noShow) {
      throw _refused(DkCode.dko09, 'attendance_marked');
    }
    if (booking.state == SessionBookingState.booked && !_of(booking.sessionId).startsAt.isAfter(_now())) {
      throw _refused(DkCode.dko09, SessionBookingRefusal.closed.wire);
    }
    final late = booking.lateAt(_now());
    if (booking.state != SessionBookingState.cancelled) {
      final s = _of(booking.sessionId);
      // a freed place goes to the first person waiting, counted here and named by _giveOn where the Demo knows them
      put(
        booking.state.holdsPlace
            ? s.withPlaces(
                taken: s.waiting > 0 ? s.taken : s.taken - 1,
                waiting: s.waiting > 0 ? s.waiting - 1 : 0,
              )
            : s.withPlaces(
                taken: s.taken,
                waiting: s.waiting > 0 ? s.waiting - 1 : 0,
              ),
      );
      _bookings[i] = (
        memberId: memberId,
        booking: MySessionBooking(
          id: booking.id,
          sessionId: booking.sessionId,
          state: SessionBookingState.cancelled,
          cancelDeadline: booking.cancelDeadline,
          cancelledLate: late,
        ),
      );
      courses?.gaveUpAlone(booking.sessionId, bookingId);
      if (booking.state.holdsPlace) {
        // in time, the class comes back to the pass; late, it stays used
        if (!late) passes?.returnFor(memberId, booking.sessionId);
        if (s.waiting > 0) _giveOn(booking.sessionId);
      }
    }
    return _answers[requestId] = SessionBookingAnswer(
      bookingId: bookingId,
      state: SessionBookingState.cancelled,
      late: late,
    );
  }

  /// As `session_move_booking_v1`: a booked place goes to another date of the same class while its free cancellation
  /// lasts, never to a waiting list; the first person waiting for the date it leaves gets that place.
  @override
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) async {
    if (_answers[requestId] case final a?) return replayed(a);
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) throw _refused(DkCode.dko09, 'unknown');
    final (:booking, :memberId) = _bookings[i];
    final from = _of(booking.sessionId), to = _of(sessionId);
    Never refuse(SessionBookingRefusal reason) => throw _refused(DkCode.dko08, reason.wire);
    if (booking.state != SessionBookingState.booked || from.appointment || !from.startsAt.isAfter(_now())) {
      refuse(SessionBookingRefusal.notMovable);
    }
    if (to.id == from.id || to.serviceId != from.serviceId || to.appointment) refuse(SessionBookingRefusal.otherClass);
    if (_bookings.any(
      (b) => b.memberId == memberId && b.booking.sessionId == to.id && b.booking.state != SessionBookingState.cancelled,
    )) {
      refuse(SessionBookingRefusal.alreadyBooked);
    }
    if (booking.lateAt(_now())) refuse(SessionBookingRefusal.tooLate);
    if (to.placesLeft == 0) refuse(SessionBookingRefusal.full);
    await cancel(workspaceId, requestId: '$requestId/from', bookingId: bookingId);
    return _answers[requestId] = await book(
      workspaceId,
      requestId: '$requestId/to',
      sessionId: sessionId,
      memberId: memberId,
    );
  }

  /// #3635 -- as `session_check_in_me_v1`: a booked or held place becomes attended from the self check-in window before
  /// the start until the end; an attended one answers the same; anything else is refused with its reason.
  @override
  Future<SessionBookingAnswer> checkIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async {
    if (_answers[requestId] case final a?) return replayed(a);
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
    final (:booking, :memberId) = _bookings[i];
    final s = _of(booking.sessionId);
    final now = _now();
    if (now.isBefore(s.startsAt.subtract(const Duration(minutes: demoSelfCheckInMinutes)))) {
      throw _tooEarly(s.startsAt);
    }
    if (!now.isBefore(s.endsAt)) throw _refused(DkCode.dko14, SessionRosterRefusal.closed.wire);
    if (booking.state != SessionBookingState.attended) {
      if (booking.state != SessionBookingState.booked && booking.state != SessionBookingState.held) {
        throw _refused(DkCode.dko14, SessionRosterRefusal.notBooked.wire);
      }
      _bookings[i] = (
        memberId: memberId,
        booking: MySessionBooking(
          id: booking.id,
          sessionId: booking.sessionId,
          state: SessionBookingState.attended,
          cancelDeadline: booking.cancelDeadline,
        ),
      );
    }
    return _answers[requestId] = SessionBookingAnswer(bookingId: bookingId, state: SessionBookingState.attended);
  }

  /// The same request's answer again, marked replayed: a class's booking, or an appointment's with its hold.
  static SessionBookingAnswer replayed(SessionBookingAnswer a) => SessionBookingAnswer(bookingId: a.bookingId,
      state: a.state, waitingPosition: a.waitingPosition, late: a.late, cancelDeadline: a.cancelDeadline,
      heldUntil: a.heldUntil, deposit: a.deposit, replayed: true);

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');

  /// A check-in to one's own place before it opens for a class starting at [startsAt]: the refusal says when it opens.
  static PostgrestException _tooEarly(DateTime startsAt) {
    final opens = startsAt.subtract(const Duration(minutes: demoSelfCheckInMinutes)).toUtc().toIso8601String();
    return PostgrestException(
      message: 'refused',
      code: DkCode.dko14,
      details: '{"reason": "${SessionRosterRefusal.tooEarly.wire}", "opens_at": "$opens"}',
    );
  }
}

/// [s] joined by [join], with nothing else changed.
BookableSession _joinedBy(BookableSession s, SessionJoinMode? join) => BookableSession(
  id: s.id,
  serviceName: s.serviceName,
  startsAt: s.startsAt,
  endsAt: s.endsAt,
  capacity: s.capacity,
  taken: s.taken,
  waiting: s.waiting,
  priced: s.priced,
  courseSeriesId: s.courseSeriesId,
  roomName: s.roomName,
  practitionerId: s.practitionerId,
  serviceId: s.serviceId,
  level: s.level,
  appointment: s.appointment,
  join: join,
  leaders: s.leaders,
);

/// #3637 -- a refusal of the Demo's sessions as the server raises it: [code] and its JSON [details].
PostgrestException demoSessionRefusal(String code, String details) =>
    PostgrestException(message: 'refused', code: code, details: details);

/// #3636 -- the classes [memberId] holds in the Demo business whose money is [money], for its calendar, as they were last
/// walked: the next read has what changed meanwhile.
List<CalendarItem> demoSessionCalendar(DemoMoney money, String memberId) {
  final book = _demoSessionBookingOf(money, money.clock)..startNow();
  return book.calendarOf(memberId);
}

/// Every session the calendar of [memberId] shows in the business whose money is [money]: their own bookings, and the ones
/// that are given -- all of them for who runs the services ([manages]), else those the person leads -- as `calendar_items`
/// has it.
List<CalendarItem> demoBusinessCalendar(DemoMoney money, String memberId, {required bool manages}) {
  final own = demoSessionCalendar(money, memberId);
  final booked = {for (final item in own) if (item.link case SessionLink(:final id)) id};
  final week = demoClassesOf(money);
  final person = demoPractitionerOf(week.workspaceId, memberId);
  return [
    ...own,
    for (final s in week.book.offered)
      if (!booked.contains(s.id) && (!s.appointment || s.taken > 0))
        if (person != null && (s.practitionerId == person || s.leaders.any((l) => l.practitionerId == person))
            case final leads when leads || manages)
          CalendarItem(
            kind: CalendarKind.session,
            id: s.id,
            at: s.startsAt,
            until: s.endsAt,
            memberId: memberId,
            title: s.serviceName,
            body: s.roomName,
            status: PlannedSessionState.scheduled.wire,
            role: leads
                ? ClassRole.of(s.leaders.where((l) => l.practitionerId == person).firstOrNull?.role.wire) ??
                    ClassRole.teacher
                : null,
            link: manages ? SessionLink(s.id, staff: true) : SessionLink(s.id, roster: true),
          ),
  ];
}

/// The same after the walk, for a reader who can wait.
Future<List<CalendarItem>> demoSessionCalendarNow(DemoMoney money, String memberId) async {
  await _demoSessionBookingOf(money, money.clock).refresh();
  return demoSessionCalendar(money, memberId);
}

/// The classes Me offers to discover: those of every Demo business in [parts], by the business's id, as one list by their
/// start. What is done with a class is done in its own business.
class _ClassDirectories implements ClassDirectory {
  const _ClassDirectories(this.parts);

  /// The businesses the person may see now; asked on every read, so that one opened later is there.
  final Map<String, ClassDirectory> Function() parts;

  /// How many classes a page has, and the one more that says another page follows.
  static const _pageAndOne = 51;

  /// The directory of [workspace], which the person sees when they act on a class of it.
  ClassDirectory _at(String workspace) => parts()[workspace]!;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    final all = <ClassListing>[];
    final teachers = <ClassTeacherOptIn>[];
    var enabled = false;
    for (final part in parts().values) {
      var page = await part.read(0, booking: booking);
      teachers.addAll(page.teachers);
      enabled = enabled || page.enabled;
      final own = [...page.items];
      while (page.items.length == _pageAndOne) {
        page = await part.read(own.length, booking: booking);
        own.addAll(page.items);
      }
      all.addAll(own);
    }
    all.sort((a, b) => a.start.compareTo(b.start));
    return ClassFeed(
      enabled: enabled,
      items: all.skip(offset).take(_pageAndOne).toList(),
      teachers: teachers,
    );
  }

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) =>
      _at(workspace).publish(workspace, kind, id, value);

  @override
  Future<void> reserve(String workspace, String id, String? cancel) => _at(workspace).reserve(workspace, id, cancel);

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) => _at(workspace).offer(workspace, session);

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
          {required String requestId, PersonalInfo? buyer, bool monthly = false}) =>
      _at(workspace).buy(workspace, session, product, requestId: requestId, buyer: buyer, monthly: monthly);

  @override
  Future<ClassPurchase> release(String workspace, String purchase) => _at(workspace).release(workspace, purchase);
}

/// #3634 -- Me's sessions in the Demo, read and acted on: the bookings of the person in each business, where they are
/// [memberId], null for a business they are no member of. The reference business is [workspaceId], whose money is [money];
/// each is named and zoned as its workspace row says; [moneyOf] a business whose own list of classes is shown.
List<Override> demoMySessionsOverride(
  DemoMoney money,
  String? Function(String workspaceId) memberId,
  String workspaceId, {
  required String Function(String workspaceId) nameOf,
  required String? Function(String workspaceId) zoneOf,
  DemoMoney? Function(String workspaceId)? moneyOf,
}) {
  // the businesses of the Demo that give classes; another one is asked for nothing, so nothing of it is built
  DemoMoney ofBusiness(String ws) => ws == workspaceId ? money : moneyOf?.call(ws) ?? money;
  Iterable<String> giving(Iterable<String> ids) =>
      ids.where((ws) => ws == workspaceId || (ws == demoStudioSpaceId && moneyOf != null));
  return [
  classDirectoryProvider.overrideWith((ref, selected) {
    InMemoryClassDirectory at(String ws, DemoSessionBooking book) => InMemoryClassDirectory(
      book, money.clock, ws, nameOf, () => memberId(selected == null ? ws : workspaceId) ?? '',
      manager: selected != null,
      zoneOf: zoneOf,
      // the reference studio shows its classes to its members until its manager chooses otherwise
      audience: ClassAudience.members,
      leadersOf: (id) => demoClassesOf(ofBusiness(ws)).book.sessionOf(id)?.leaders ?? const [],
    );
    // a business shows its own classes, Me those of every business the person is in
    if (selected != null) return at(selected, _bookingNamedFor(ref, demoClassesOf(ofBusiness(selected)).book));
    final made = <String, ClassDirectory>{};
    return _ClassDirectories(() => {
      for (final ws in giving(const [demoFirstSpaceId, demoStudioSpaceId]))
        if (ws == workspaceId || memberId(ws) != null)
          ws: made[ws] ??= at(ws, demoClassesOf(ofBusiness(ws)).book),
    });
  }),
  mySessionsRepositoryProvider.overrideWithValue(InMemoryMySessions(
    items: () => [
      for (final ws in giving(const [demoFirstSpaceId, demoStudioSpaceId]))
        if (memberId(ws) case final id?)
          ..._demoMySessions(ofBusiness(ws), id, workspaceId: ws, workspaceName: nameOf(ws)),
    ],
    zoneOf: zoneOf,
  )),
  // a place waited for is given back or taken in the same book the class page uses
  mySessionBookingPortProvider.overrideWith(
    (ref, source) {
      // what pays for a class booked in the business that is open
      if (moneyOf != null) ref.read(deskTasksPortProvider);
      return DemoMyBookings((ws) => demoClassesOf(ofBusiness(ws)).book);
    },
  ),
  // and a course is one entry there, given up in the book of the studio
  mySessionCoursePortProvider.overrideWith((ref, source) => ref.watch(sessionCoursePortProvider)),
  ];
}

/// #3634 -- [memberId]'s bookings in the Demo business [workspaceId] whose money is [money], for Me.
List<MySessionItem> _demoMySessions(
  DemoMoney money,
  String memberId, {
  required String workspaceId,
  required String workspaceName,
}) => (_demoSessionBookingOf(money, money.clock)..startNow())
    .mineOf(memberId, workspaceId: workspaceId, workspaceName: workspaceName);

/// The bookings of one Demo business ([owner], its money): one book for the session, on the Demo's clock.
DemoSessionBooking _demoSessionBookingOf(DemoMoney owner, DateTime Function() now) => demoClassesOf(owner).book;

/// Puts the courses the business whose money is [owner] starts with into [book]: Studio Brighton's, where the catalogue
/// has it.
void _startCourses(DemoMoney owner, DemoSessionBooking book, DateTime Function() now) {
  final courses = book.courses = DemoSessionCourses(owner, book);
  if (!owner.services.any((s) => s.id == demoBrightonCourse.id)) return;
  courses
    ..follow(demoStudioSpaceId, demoStudioCourseEntry(demoDateOf(now())), workspaceLocationOf(demoStudioZone))
    ..start(demoStudioCourseSeriesId,
        memberId: demoStudioCoursePaid.memberId, person: demoStudioCoursePaid.name,
        invoice: (id: demoStudioCourseInvoiceId, number: demoStudioCourseInvoiceNumber))
    ..start(demoStudioCourseSeriesId, memberId: demoStudioCourseOpen.memberId, person: demoStudioCourseOpen.name);
}

/// The classes the practitioner [practitionerId] leads in the business whose money is [money], alone or beside others,
/// with their role in each.
Future<List<({BookableSession session, LeaderRole role})>> demoClassesLedBy(
  DemoMoney money,
  String practitionerId,
) async {
  final book = demoClassesOf(money).book;
  await book.refresh();
  return [
    for (final s in book.offered)
      if (!s.appointment)
        for (final l in s.leaders.isEmpty ? [SessionLeader(s.practitionerId)] : s.leaders)
          if (l.practitionerId == practitionerId) (session: s, role: l.role),
  ];
}

/// The courses of the Demo's business, answering the person who looks.
DemoSessionCourses _demoCoursesOf(Ref ref, DemoMoney owner) =>
    _bookingNamedFor(ref, _demoSessionBookingOf(owner, owner.clock)).courses!
      ..me = (() => ref.read(myMemberProvider).value?.id ?? '')
      ..names = (() => ref.read(memberNamesProvider.future))
      ..heldDates = ((entryId, dates) {
        final timetable = ref.read(sessionTimetableRepositoryProvider);
        if (timetable is InMemorySessionTimetable) timetable.booked[entryId] = dates;
      })
      ..vatPercent = () =>
          vatRegimeFromWire(ref.read(currentWorkspaceProvider).value?.vatRegime ?? '') == VatRegime.vatRegistered
          ? owner.vatRates.where((r) => r.isDefault).firstOrNull?.percent
          : null;

/// What a class of the service [serviceId] costs: its price in [owner]'s catalogue when it is offered there as a class,
/// else the Demo's own (`demoClassPrices`), 0 for a free one.
int _demoPriceOf(DemoMoney owner, String serviceId) =>
    owner.services
        .where((s) => s.id == serviceId && s.session.offeredAs?.wire == 'class')
        .map((s) => s.priceCents)
        .firstOrNull ??
    demoClassPrices[serviceId] ??
    0;

/// The price of [s] for the person of the Demo, as the server answers it: null for a free class, with the business's own
/// VAT, and covered when something they hold on the day of the class pays for it. What the passes of the Demo do not
/// cover ([demoClassesOutsidePasses]) keeps its price.
Future<ClassPrice?> _demoClassPrice(Ref ref, DemoMoney owner, String workspaceId, BookableSession s) async {
  final minor = _demoPriceOf(owner, s.serviceId);
  if (minor == 0) return null;
  final workspace = await ref.read(currentWorkspaceProvider.future);
  final member = await ref.read(myMemberProvider.future);
  final charged = vatRegimeFromWire(workspace?.vatRegime ?? '') == VatRegime.vatRegistered;
  final held = member == null || demoClassesOutsidePasses.contains(s.serviceId)
      ? const SessionHoldings()
      : await ref.read(sessionHoldingsPortProvider).holdingsOf(workspaceId, member.id);
  return ClassPrice(
    sessionId: s.id,
    priceMinor: minor,
    currency: workspace?.currencyCode ?? 'EUR',
    vatCharged: charged,
    vatPercent: charged ? owner.vatRates.where((r) => r.isDefault).firstOrNull?.percent : null,
    covered: held.entitlements.any(
      (e) => e.paysFor(demoDateOf(s.startsAt), categoryId: _demoCategoryOf(owner, s.serviceId)),
    ),
  );
}

/// The category the service [serviceId] stands in in [owner]'s catalogue, as it is now; null in none.
String? _demoCategoryOf(DemoMoney owner, String serviceId) =>
    owner.services.where((s) => s.id == serviceId).map((s) => s.categoryId).where((id) => id.isNotEmpty).firstOrNull;

// The Demo's requests to join a class, as the server keeps them, over the same book of classes the Classes page
// and Me read: Advanced inversions, joined on request, with one request accepted (Ellie, whose place it booked), one
// declined with a reason, one waiting, and one that lapsed unanswered on the Saturday before. A request is refused as the
// server refuses it (booked directly, requests closed a day before the start, a place already held, one already
// waiting, a message or a reason too long, one's own request, one already answered); an accepted request books the
// place in the same book, refused when the class is full (the business's default); the same request id answers once.

/// How long before now (or before last week's class) the seeded requests were sent.
const _requestSentBefore = Duration(days: 3);

/// A day: the open request was sent a day ago, and the answered ones were answered a day ago.
const _oneDay = Duration(days: 1);

/// How long before a class of the past years its people were checked in.
const _cameBefore = Duration(minutes: 5);

/// The requests of one Demo book, seeded once, kept as long as the book.
final _requestsOf = Expando<DemoTable<JoinRequest>>('demo join requests');

/// The answers already given, by request id, for each book.
final _answersOf = Expando<Map<String, JoinRequestAnswer>>('demo join answers');

/// The ways to join set on sessions the book does not hold (the Demo's rosters keep their own sessions), for each book.
final _modesOf = Expando<Map<String, SessionJoinMode?>>('demo join modes');

/// The Demo's requests over [book], seen by the member [me] who decides when [decides] says so.
@visibleForTesting
class DemoSessionJoinRequests implements SessionJoinRequestPort {
  DemoSessionJoinRequests(
    this.book, {
    required this.me,
    required this.decides,
    required this.now,
    this.nameOf,
  });

  final DemoSessionBooking book;

  /// The member who asks: their own requests, and nobody decides their own.
  final String Function() me;

  /// Whether the member who asks may decide requests (whoever books for anyone).
  final bool Function() decides;
  final DateTime Function() now;

  /// The name the business knows a member by, for a request they send; null names them by nothing.
  final String Function(String memberId)? nameOf;

  DemoTable<JoinRequest> get _requests => _requestsOf[book] ??= _seed();
  Map<String, JoinRequestAnswer> get _answers => _answersOf[book] ??= {};

  /// The four requests of the scenario, each in the state the server would hold it in now.
  DemoTable<JoinRequest> _seed() {
    final asked = book.onRequest;
    const open = Duration(hours: SettingDefaults.sessionsRequestCloseHours);
    final class_ = asked.where((s) => s.startsAt.subtract(open).isAfter(now())).firstOrNull;
    final lastWeek = asked.where((s) => s.startsAt.isBefore(now())).lastOrNull;
    // a business without a class on request has no request
    if (class_ == null || lastWeek == null) return DemoTable((r) => r.id);
    const close = Duration(hours: SettingDefaults.sessionsRequestCloseHours);
    final today = now();
    JoinRequest request(
      String id,
      String member,
      String person,
      BookableSession s,
      JoinRequestState state, {
      String? message,
      String? reason,
      JoinRequestOutcome? outcome,
      Duration sentBefore = _requestSentBefore,
    }) => JoinRequest(
      id: 'demo-join-request-$id',
      sessionId: s.id,
      memberId: member,
      person: person,
      state: state,
      service: s.serviceName,
      startsAt: s.startsAt,
      message: message,
      reason: reason,
      outcome: outcome,
      lapsesAt: s.startsAt.subtract(close),
      sentAt: today.subtract(sentBefore),
      decidedAt: state == JoinRequestState.requested
          ? null
          : today.subtract(_oneDay),
    );
    return DemoTable((r) => r.id, [
      request(
        'accepted',
        demoStudioInversionsMember,
        'Ellie Hughes',
        class_,
        JoinRequestState.accepted,
        outcome: JoinRequestOutcome.booked,
      ),
      request(
        'declined',
        'brighton-customer-shah',
        'Priya Shah',
        class_,
        JoinRequestState.declined,
        message: 'I would like to learn the headstand.',
        reason: 'This class is for those who hold a headstand alone: Yoga flow prepares for it.',
      ),
      request(
        'open',
        'brighton-customer-ellis',
        'Tom Ellis',
        class_,
        JoinRequestState.requested,
        message: 'I practise forearm stands at home.',
        sentBefore: _oneDay,
      ),
      // sent for last Saturday's class, nobody answered it before requests closed
      JoinRequest(
        id: 'demo-join-request-lapsed',
        sessionId: lastWeek.id,
        memberId: 'brighton-customer-carter',
        person: 'Sam Carter',
        state: JoinRequestState.lapsed,
        service: lastWeek.serviceName,
        startsAt: lastWeek.startsAt,
        lapsesAt: lastWeek.startsAt.subtract(close),
        sentAt: lastWeek.startsAt.subtract(_requestSentBefore),
        decidedAt: lastWeek.startsAt.subtract(close),
      ),
    ]);
  }

  /// [r] as it stands now: a request still waiting at its lapse time has lapsed, as the server's job leaves it.
  JoinRequest _now(JoinRequest r) =>
      r.waits && r.lapsesAt != null && !now().isBefore(r.lapsesAt!)
      ? _with(r, JoinRequestState.lapsed, decidedAt: r.lapsesAt)
      : r;

  /// [r] in [state], with what the decision gave.
  static JoinRequest _with(
    JoinRequest r,
    JoinRequestState state, {
    DateTime? decidedAt,
    String? reason,
    JoinRequestOutcome? outcome,
    bool mayDecide = false,
  }) => JoinRequest(
    id: r.id,
    sessionId: r.sessionId,
    courseSeriesId: r.courseSeriesId,
    memberId: r.memberId,
    person: r.person,
    state: state,
    service: r.service,
    startsAt: r.startsAt,
    message: r.message,
    lapsesAt: r.lapsesAt,
    sentAt: r.sentAt,
    decidedAt: decidedAt ?? r.decidedAt,
    reason: reason ?? r.reason,
    outcome: outcome ?? r.outcome,
    mayDecide: mayDecide,
  );

  /// Every request of the book as it stands now, whoever sent it: what a scenario checks the seed by.
  List<JoinRequest> get all => [for (final r in _requests) _now(r)];

  @override
  Future<List<JoinRequest>> waiting(
    String workspaceId, {
    String? sessionId,
  }) async {
    await book.refresh();
    return [
      if (decides())
        for (final r in _requests.map(_now))
          if (r.waits && (sessionId == null || r.sessionId == sessionId))
            _with(r, r.state, mayDecide: r.memberId != me()),
    ];
  }

  @override
  Future<List<JoinRequest>> mine(String workspaceId) async {
    await book.refresh();
    return [
      for (final r in _requests.map(_now))
        if (r.memberId == me() && r.startsAt.isAfter(now())) r,
    ];
  }

  @override
  Future<JoinRequestAnswer> send(
    String workspaceId, {
    required String requestId,
    String? sessionId,
    String? courseSeriesId,
    required String memberId,
    String? message,
  }) async {
    await book.refresh();
    if (_answers[requestId] case final a?) return _replayed(a);
    final s =
        book.sessionOf(sessionId ?? '') ??
        (throw _refused(DkCode.dko08, '{"reason": "not_bookable"}'));
    if (s.join != SessionJoinMode.request) {
      throw _refused(DkCode.dko08, '{"reason": "request_direct"}');
    }
    const close = Duration(hours: SettingDefaults.sessionsRequestCloseHours);
    if (!now().isBefore(s.startsAt.subtract(close))) {
      throw _refused(
        DkCode.dko08,
        '{"reason": "requests_closed", "hours": ${SettingDefaults.sessionsRequestCloseHours}}',
      );
    }
    final held = await book.bookingsOf(workspaceId, memberId);
    if (held.any(
      (b) => b.sessionId == s.id && b.state != SessionBookingState.cancelled,
    )) {
      throw _refused(DkCode.dko08, '{"reason": "already_booked"}');
    }
    if (_requests
        .map(_now)
        .any((r) => r.memberId == memberId && r.waits && r.sessionId == s.id)) {
      throw _refused(DkCode.dko08, '{"reason": "request_waiting"}');
    }
    const max = SettingDefaults.sessionsRequestMessageMax;
    if (joinTextTooLong(message ?? '', max)) {
      throw _refused(
        DkCode.dko08,
        '{"reason": "message_too_long", "max": $max}',
      );
    }
    final r = JoinRequest(
      id: 'demo-join-request-${_requests.length + 1}',
      sessionId: s.id,
      memberId: memberId,
      person: nameOf?.call(memberId) ?? '',
      state: JoinRequestState.requested,
      service: s.serviceName,
      startsAt: s.startsAt,
      message: message,
      lapsesAt: s.startsAt.subtract(close),
      sentAt: now(),
    );
    _requests.add(r);
    return _answers[requestId] = JoinRequestAnswer(
      joinRequestId: r.id,
      state: r.state,
      lapsesAt: r.lapsesAt,
    );
  }

  @override
  Future<JoinRequestAnswer> decide(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
    required bool accept,
    String? reason,
  }) async {
    await book.refresh();
    final i = _requests.indexOfId(joinRequestId);
    if (i < 0 || !decides()) {
      throw _refused(DkCode.dko08, '{"reason": "not_allowed"}');
    }
    if (_requests[i].memberId == me()) {
      throw _refused(DkCode.dko08, '{"reason": "own_request"}');
    }
    if (joinTextTooLong(reason ?? '', declineReasonMax)) {
      throw _refused(
        DkCode.dko08,
        '{"reason": "reason_too_long", "max": $declineReasonMax}',
      );
    }
    if (_answers[requestId] case final a?) return _replayed(a);
    final r = _now(_requests[i]);
    if (!r.waits) {
      throw _refused(
        DkCode.dko08,
        '{"reason": "request_decided", "state": "${r.state.wire}"}',
      );
    }
    if (!accept) {
      _requests[i] = _with(
        r,
        JoinRequestState.declined,
        decidedAt: now(),
        reason: reason,
      );
      return _answers[requestId] = JoinRequestAnswer(
        joinRequestId: r.id,
        state: JoinRequestState.declined,
      );
    }
    // the business's default refuses the acceptance of a full class: the request keeps waiting
    if ((book.sessionOf(r.sessionId!)?.placesLeft ?? 0) == 0) {
      throw _refused(DkCode.dko08, '{"reason": "request_full"}');
    }
    final booked = await book.book(
      workspaceId,
      requestId: 'join-${r.id}',
      sessionId: r.sessionId!,
      memberId: r.memberId,
    );
    _requests[i] = _with(
      r,
      JoinRequestState.accepted,
      decidedAt: now(),
      outcome: JoinRequestOutcome.booked,
    );
    return _answers[requestId] = JoinRequestAnswer(
      joinRequestId: r.id,
      state: JoinRequestState.accepted,
      outcome: booked.state == SessionBookingState.waiting
          ? JoinRequestOutcome.waiting
          : JoinRequestOutcome.booked,
      waitingPosition: booked.waitingPosition,
    );
  }

  @override
  Future<JoinRequestAnswer> withdraw(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
  }) async {
    if (_answers[requestId] case final a?) return _replayed(a);
    final i = _requests.indexOfId(joinRequestId);
    if (i < 0 || _requests[i].memberId != me()) throw _refused(DkCode.dko09, '{"reason": "unknown"}');
    final r = _now(_requests[i]);
    if (!r.waits) {
      throw _refused(
        DkCode.dko09,
        '{"reason": "request_decided", "state": "${r.state.wire}"}',
      );
    }
    _requests[i] = _with(r, JoinRequestState.withdrawn, decidedAt: now());
    return _answers[requestId] = JoinRequestAnswer(
      joinRequestId: r.id,
      state: JoinRequestState.withdrawn,
    );
  }

  @override
  Future<SessionJoinChoice> joinModeOf(
    String workspaceId,
    String sessionId,
  ) async => SessionJoinChoice(
    own: book.sessionOf(sessionId)?.join ?? _modesOf[book]?[sessionId],
  );

  @override
  Future<SessionJoinMode> setJoinMode(
    String workspaceId,
    String sessionId,
    SessionJoinMode? mode,
  ) async {
    final s = book.sessionOf(sessionId);
    if (s == null) {
      (_modesOf[book] ??= {})[sessionId] = mode;
      return mode ?? SessionJoinMode.direct;
    }
    book.put(_joinedBy(s, mode));
    // the Demo's services and business set no way of their own: a session without one is booked
    return mode ?? SessionJoinMode.direct;
  }

  static JoinRequestAnswer _replayed(JoinRequestAnswer a) => JoinRequestAnswer(
    joinRequestId: a.joinRequestId,
    state: a.state,
    outcome: a.outcome,
    waitingPosition: a.waitingPosition,
    lapsesAt: a.lapsesAt,
    replayed: true,
  );

  static PostgrestException _refused(String code, String details) =>
      PostgrestException(message: 'refused', code: code, details: details);
}
