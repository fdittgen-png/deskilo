// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide in the demo, read from each space's own fixture the way
// the server's detectors (`workspace_setup_status`, `workspace_readiness`)
// read its tables: a step is ready when the space holds what the step's
// evidence names. The features come from the space's row as it stands, so
// a level changed in the guide changes which steps apply; Later and Mark
// as done are kept per space, in memory, like everything a visitor does.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatRegimeFromWire;

import '../../../features/events/domain/validation_policy.dart';
import '../../../features/money/domain/dunning.dart';
import '../../../features/money/domain/invoice_pdf_template.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/setup_status.dart';
import '../../../features/workspace/domain/setup_step_id.dart';
import '../../../features/workspace/domain/setup_steps.dart';
import '../../../features/workspace/domain/workspace.dart';
import '../../settings/settings.dart' show SettingsStore;
import '../demo_setting_seed.dart' show demoKindOf, demoStoredSetting;
import '../demo_spaces.dart' show DemoSpaceKey;
import '../seed/demo_session_seed.dart'
    show demoSessionPractitioners, demoSessionRooms, demoSessionSetupEvidence, demoSessionTimetable;
import '../seed/demo_setup_status.dart';
import 'book_profile_repository.dart';
import 'demo_money.dart';
import 'event_repository.dart';
import 'floor_plan_repository.dart';
import 'local_setup_repository.dart';
import 'premises_lease_repository.dart';
import 'public_directory_repository.dart';
import 'reservation_repository.dart';
import 'supplier_repository.dart';
import 'workspace_asset_repository.dart';
import 'workspace_repository.dart';

/// The purchase side, the books and the public page of a space that is set up
/// with them.
class DemoSetupBooks {
  const DemoSetupBooks({
    required this.suppliers,
    required this.leases,
    required this.assets,
    required this.books,
    required this.directory,
  });

  final FakeSupplierRepository suppliers;
  final FakePremisesLeaseRepository leases;
  final FakeWorkspaceAssetRepository assets;
  final FakeBookProfileRepository books;
  final FakeDirectoryRepository directory;
}

/// Where one demo space's rows live.
class DemoSetupSources {
  const DemoSetupSources({
    required this.space,
    required this.plan,
    required this.reservations,
    required this.money,
    required this.events,
    this.books,
    this.decided = const {},
  });

  final FakeWorkspaceRepository space;
  final FakeFloorPlanRepository plan;
  final FakeReservationRepository reservations;
  final DemoMoney money;
  final FakeEventRepository events;

  /// Null for a space that keeps no books of its own.
  final DemoSetupBooks? books;

  /// The evidence no demo can hold — a payment provider's account, an
  /// e-invoicing platform, an export recorded by a server — decided from
  /// what the space is.
  final Set<String> decided;
}

/// Pézenas runs every process, so it has a payment provider's account, an
/// e-invoicing platform and a recent export; the demo holds none of them,
/// and says so here. Leipzig, new, has none either.
const demoMainSpaceDecidedEvidence = {
  'online_payments',
  'einvoicing',
  'recovery',
  // #3962 — its assistant is connected and its policy exposed, in the
  // Demo's own fakes rather than a store the setup guide reads.
  'assistant',
};

/// The manual steps Pézenas's owner marked done: the server cannot verify
/// them, so only the owner's word makes them ready.
const demoMainSpaceMarkedDone = {
  'new_members',
  'notifications',
  'limits',
  'session_rules',
  'employees',
};

/// The practice is at work too: it takes its deposits online and sends its invoices to companies as e-invoices.
const demoPracticeDecidedEvidence = {'online_payments', 'einvoicing', 'recovery'};

/// The manual steps the practice's owner marked done.
const demoPracticeMarkedDone = {
  'new_members',
  'notifications',
  'limits',
  'session_rules',
  'client_records',
};

/// The setup guide of the demo's spaces, each from its [spaces] sources;
/// [rows] holds the spaces' rows, whose features decide what applies, and
/// [acknowledged] what each space's owner set aside or marked done.
class DemoSetupRepository extends FakeLocalSetupRepository {
  DemoSetupRepository({
    required this.rows,
    this.spaces = const {},
    this.sourcesOf,
    this.workOf,
    this.settings,
    Map<String, Set<String>> acknowledged = const {},
  }) : _acknowledged = {
         for (final e in acknowledged.entries) e.key: {...e.value},
       } {
    // #3703 -- one journey from before sources, one with a confirmed answer and an assumed one
    seedDemoJourneys(earlier: DemoSpaceKey.leipzig.id, head: DemoSpaceKey.home.id);
  }

  final FakeWorkspaceRepository rows;
  final Map<String, DemoSetupSources> spaces;

  /// #3846 — the sources of a space, made when the guide of that space is
  /// read, for the spaces [spaces] does not list.
  final DemoSetupSources? Function(String workspaceId)? sourcesOf;

  /// What a space keeps of quotes and projects; null for a guide without either, which then has none.
  final Future<DemoSetupWork> Function(String workspaceId)? workOf;

  /// The settings of the Demo, which hold a space's main kind and the owner's choice of the first goal, so that the guide
  /// and the editor of the settings show the same; null for a guide without settings, which keeps the choice itself and
  /// knows no kind.
  final SettingsStore? settings;
  final Map<String, Set<String>> _acknowledged;

  /// Stores the choice as the server's setting `business.first_goal` does.
  @override
  Future<void> chooseFirstGoal(String workspaceId, SetupGoal? goal) async {
    final store = settings;
    if (store == null) return super.chooseFirstGoal(workspaceId, goal);
    await store.setValue(workspaceId: workspaceId, key: setupGoalSettingKey, value: goal?.code ?? 'none');
  }

  @override
  Future<SetupStatus> setupStatus(String workspaceId) async {
    final row = rows.workspaces.where((w) => w.id == workspaceId).firstOrNull;
    final sources = spaces[workspaceId] ?? sourcesOf?.call(workspaceId);
    if (row == null || sources == null) return const SetupStatus();
    final ready = await _demoSetupEvidence(row, sources);
    final work = await workOf?.call(workspaceId) ?? (quoteSent: false, project: false, open: false, timed: false);
    final status = demoSetupStatus(
      row.featureFlags,
      country: row.countryCode,
      ready: ready,
      acknowledged: {...?_acknowledged[workspaceId]},
      kind: await demoKindOf(settings, workspaceId),
      goals: (
        reached: {
          ..._reachedGoals(workspaceId, sources.money),
          if (work.quoteSent) SetupGoal.quote,
          if (work.timed) SetupGoal.time,
        },
        wish: await demoStoredSetting(settings, workspaceId, setupGoalSettingKey) ?? firstGoals[workspaceId] ?? '',
      ),
    );
    final first = status.firstGoal;
    if (first == null || first.reached) return status;
    return SetupStatus(
      steps: status.steps,
      milestones: status.milestones,
      goalChoices: status.goalChoices,
      firstGoal: first.answered(
        _goalAnswer(first.goal, (
          id: workspaceId,
          money: sources.money,
          members: _activeMembers(workspaceId, sources),
          ready: ready,
          work: work,
          asksVat: status.steps.any((s) => s.step == 'vat' && s.state != SetupStepState.notApplicable),
        )),
      ),
    );
  }

  /// The server's refusals (0545): a step it verifies and a milestone waits
  /// for cannot be set aside, nor one with nothing left to do.
  @override
  Future<void> acknowledgeStep(String workspaceId, String step) async {
    final s = (await setupStatus(workspaceId)).steps
        .where((x) => x.step == step)
        .firstOrNull;
    if (s == null) throw ArgumentError.value(step, 'step', 'no such step');
    if (s.required && !s.manual) {
      throw StateError('a required step cannot be set aside for later');
    }
    if (!s.open) throw StateError('this step has nothing left to set aside');
    _acknowledged.putIfAbsent(workspaceId, () => {}).add(step);
  }

  @override
  Future<void> clearStepAcknowledgement(
    String workspaceId,
    String step,
  ) async => _acknowledged[workspaceId]?.remove(step);
}

// Whether the first goal can be done: the pieces the server names (`setup_goal_ready`), in its order.

/// What a space keeps of quotes and projects: whether a quote was sent, whether it has a project, one that is open and has
/// begun, and whether time was recorded.
typedef DemoSetupWork = ({bool quoteSent, bool project, bool open, bool timed});

/// What [_goalAnswer] reads of the space [id]: its [money], its active
/// [members], its [work], and the steps of its guide that are [ready].
typedef _GoalFacts = ({
  String id,
  DemoMoney money,
  List<Member> members,
  Set<String> ready,
  DemoSetupWork work,
  bool asksVat,
});

/// Whether [goal] can be done in the space of [facts], or the piece it lacks.
SetupGoalAnswer _goalAnswer(SetupGoal goal, _GoalFacts facts) {
  final lacks = switch (goal) {
    SetupGoal.time => _firstOf([
      (SetupGoalPiece.noProject, !facts.work.project),
      (SetupGoalPiece.noOpenProject, !facts.work.open),
    ]),
    SetupGoal.classBooking => _classLacks(facts),
    SetupGoal.appointment => _appointmentLacks(facts),
    SetupGoal.placeBooking => _firstOf([
      (SetupGoalPiece.noPlace, !facts.ready.contains('places')),
      (SetupGoalPiece.noOpenDay, !facts.ready.contains('hours')),
      (SetupGoalPiece.noPrice, !facts.ready.contains('pricing')),
    ]),
    SetupGoal.membershipFee => _feeLacks(facts),
    SetupGoal.invoice || SetupGoal.quote => _firstOf([
      (SetupGoalPiece.noIdentity, !facts.ready.contains('legal_identity')),
      (SetupGoalPiece.noVat, facts.asksVat && !facts.ready.contains('vat')),
      (SetupGoalPiece.noCustomer, !facts.members.any((m) => !m.isOwner)),
    ]),
  };
  if (lacks != null) return SetupGoalLacks(lacks);
  // who is to book needs the right to it, once there is something to book
  final booked = goal.steps.contains(SetupStepId.memberRights);
  return booked && !facts.ready.contains('member_rights')
      ? const SetupGoalLacks(SetupGoalPiece.membersMayNotBook)
      : const SetupGoalCan();
}

/// The first piece of [checks] that is missing; null when none is.
SetupGoalPiece? _firstOf(List<(SetupGoalPiece, bool)> checks) {
  for (final (piece, missing) in checks) {
    if (missing) return piece;
  }
  return null;
}

/// What the class lacks that comes furthest, as the server picks it. A class
/// repeats every week, so one with places has a coming date with a free one.
SetupGoalPiece? _classLacks(_GoalFacts facts) {
  final teachers = {
    for (final p in [...?demoSessionPractitioners[facts.id]])
      if (!p.retired) p.id,
  };
  final rooms = {
    for (final r in [...?demoSessionRooms[facts.id]])
      if (!r.retired) r.id,
  };
  final online = {
    for (final s in facts.money.services)
      if (s.session.online) s.id,
  };
  const order = [SetupGoalPiece.noClass, SetupGoalPiece.classFull, SetupGoalPiece.noTeacher, SetupGoalPiece.noRoom];
  var best = 0;
  for (final entry in [...?demoSessionTimetable(facts.money.clock())[facts.id]]) {
    if (entry.retired) continue;
    final lacks = _firstOf([
      (SetupGoalPiece.classFull, entry.capacity < 1),
      (SetupGoalPiece.noTeacher, !teachers.contains(entry.practitionerId)),
      (SetupGoalPiece.noRoom, !online.contains(entry.serviceId) && !rooms.contains(entry.roomId)),
    ]);
    if (lacks == null) return null;
    if (order.indexOf(lacks) > best) best = order.indexOf(lacks);
  }
  return order[best];
}

/// What stands between a client and an appointment. Hours are weekly, so who
/// has some has a free time in one of the coming weeks.
SetupGoalPiece? _appointmentLacks(_GoalFacts facts) {
  final offered = {
    for (final s in facts.money.services)
      if (s.workspaceId == facts.id && s.active && s.session.byAppointment) s.id,
  };
  final givers = [
    for (final p in [...?demoSessionPractitioners[facts.id]])
      if (!p.retired && p.serviceIds.any(offered.contains)) p,
  ];
  return _firstOf([
    (SetupGoalPiece.noService, offered.isEmpty),
    (SetupGoalPiece.nobodyOffers, givers.isEmpty),
    (SetupGoalPiece.noHours, givers.every((p) => p.hours.isEmpty)),
  ]);
}

/// A membership with a fee, and somebody besides the owner who is on it.
SetupGoalPiece? _feeLacks(_GoalFacts facts) {
  final bands = [
    for (final b in facts.money.feeBands)
      if (b.workspaceId == facts.id && b.feeCents > 0) b,
  ];
  return _firstOf([
    (SetupGoalPiece.noFee, bands.isEmpty),
    (
      SetupGoalPiece.nobodyOnFee,
      !facts.members.any(
        (m) => !m.isOwner && bands.any((b) => b.fromPct <= m.subscriptionPct && m.subscriptionPct <= b.toPct),
      ),
    ),
  ]);
}

/// The first goals that have happened in the space [id]. The seed books a
/// client in every timetable and with every practitioner it has, so those
/// stand for the bookings; a place booked is a step of the guide itself.
Set<SetupGoal> _reachedGoals(String id, DemoMoney money) {
  final issued = [
    for (final i in money.invoices)
      if (i.workspaceId == id && !i.isCreditNote) i,
  ];
  final sessions = demoSessionSetupEvidence(id, money.clock());
  return {
    if (issued.isNotEmpty) SetupGoal.invoice,
    if (issued.any((i) => i.lines.any((l) => l.kind == 'subscription')))
      SetupGoal.membershipFee,
    if (sessions['session_timetable'] ?? false) SetupGoal.classBooking,
    if (sessions['session_practitioners'] ?? false) SetupGoal.appointment,
  };
}

/// The steps whose evidence [row]'s space holds, by step id.
Future<Set<String>> _demoSetupEvidence(
  Workspace row,
  DemoSetupSources sources,
) async {
  final holds = {
    ..._rowEvidence(row, await sources.space.fetchOpenWeekdays(row.id)),
    ..._fixtureEvidence(row, sources),
    ...await _booksEvidence(row.id, sources.books),
    for (final key in sources.decided) key: true,
  };
  return {
    for (final s in setupSteps)
      if (holds[s.evidence] ?? false) s.id,
  };
}

/// What the space's own row says.
Map<String, bool> _rowEvidence(Workspace w, List<int> openWeekdays) {
  final basics = w.timezone.isNotEmpty && w.currencyCode.isNotEmpty;
  final memberGrants = w.rolePermissions['member'];
  return {
    'basics': basics,
    'hours': basics && openWeekdays.isNotEmpty,
    'member_rights':
        memberGrants is List && memberGrants.contains('makeReservations'),
    'payment_methods': w.paymentInstructions.values.any(
      (v) => '$v'.trim().isNotEmpty,
    ),
    'look': w.branding.isNotEmpty,
    'legal_identity':
        w.legalId.trim().isNotEmpty &&
        (w.street.trim().isNotEmpty || w.address.trim().isNotEmpty),
  };
}

/// The active members of the space [id].
List<Member> _activeMembers(String id, DemoSetupSources s) => [
  for (final m in [s.space.myMember, ...s.space.otherMembers])
    if (m.workspaceId == id && m.status == MemberStatus.active) m,
];

/// What the space's members, plan, bookings, money and rules hold.
Map<String, bool> _fixtureEvidence(Workspace row, DemoSetupSources s) {
  final id = row.id;
  final members = _activeMembers(id, s);
  final money = s.money;
  return {
    'places': _placesReady(id, s),
    'invite': members.length > 1,
    'pricing': money.feeBands.any((b) => b.workspaceId == id),
    'services': money.services.any((x) => x.workspaceId == id && x.active),
    // #3641 -- the sessions: a service offered as a class or an appointment, and what the seed sets up
    'session_services': money.services.any((x) => x.workspaceId == id && x.active && x.session.offered),
    ...demoSessionSetupEvidence(id, money.clock()),
    // #4690 the home space combines the roles and the uses: Bruno Kessler (member-2) supplies its mats, his supplier
    // record linked to him and, confirmed, to his business Kessler Conseil (demo_party_seed, demo_party_link_seed);
    // the Studio has its rental prices by the hour, the half day and the day (demo_space_rentals). Both advisers of the
    // practice are linked to the members they are
    'shared_roles': id == DemoSpaceKey.home.id || id == DemoSpaceKey.practice.id,
    'space_rental': id == DemoSpaceKey.home.id,
    'approvals': !s.events.policies.any(
      (p) => p.workspaceId == id && _tooFewValidators(p, members),
    ),
    'kiosk': members.any((m) => m.isKiosk),
    // A rate in use, or the confirmed answer that the business charges none.
    'vat':
        money.vatRates.any((r) => r.active) ||
        (vatRegimeFromWire(row.vatRegime) != VatRegime.vatRegistered && row.vatRegimeConfirmedAt != null),
    'numbering': money.numberSequences.isNotEmpty,
    // A template or rules the space saved, not the ones a space without
    // any is served.
    'documents': !identical(money.pdfTemplate, InvoicePdfTemplate.empty),
    'reminders': !identical(money.dunningRules, DunningRules.defaults),
    'first_booking': s.reservations.reservations.any(
      (r) =>
          r.workspaceId == id &&
          const {
            ReservationStatus.reserved,
            ReservationStatus.checkedIn,
            ReservationStatus.completed,
          }.contains(r.status),
    ),
  };
}

/// Whether fewer active members may decide under [p] than it needs: the
/// owner, then by scope every member, the listed ones, or the admins it
/// admits (0294).
bool _tooFewValidators(ValidationPolicy p, List<Member> members) =>
    p.requiredCount >
    members.where((m) {
      final listed = p.eligibleAdminIds.contains(m.id);
      return m.isOwner ||
          switch (p.validatorScope) {
            'members' => true,
            'listed' => listed,
            _ =>
              m.isAdmin &&
                  p.adminsMayValidate &&
                  (p.eligibleAdminIds.isEmpty || listed),
          };
    }).length;

/// What the space's purchase side, books and public page hold.
Future<Map<String, bool>> _booksEvidence(String id, DemoSetupBooks? b) async {
  if (b == null) return const {};
  return {
    'purchases': (await b.suppliers.fetchSuppliers(id)).isNotEmpty,
    'lease': (await b.leases.fetchLeases(id)).isNotEmpty,
    'assets': (await b.assets.fetchAssets(id)).isNotEmpty,
    'accounting': (await b.books.fetchBookProfiles(id)).isNotEmpty,
    'public_page': b.directory.pages.containsKey(id),
  };
}

/// #3282 — a space's places are ready when every site Reserve can open has a
/// seat on its plan, not when a seat stands at one site somewhere: an empty
/// site's plan would contradict a "ready" setup.
bool _placesReady(String id, DemoSetupSources s) {
  final plan = s.plan;
  final siteOf = {
    for (final l in plan.levels)
      if (l.workspaceId == id) l.id: l.siteId,
  };
  final levelOfOffice = {for (final o in plan.offices) o.id: o.levelId};
  final levelOfDesk = {
    for (final d in plan.desks) d.id: levelOfOffice[d.officeId],
  };
  // The sites with a seat; null stands for the default site.
  final seated = <String?>{
    for (final seat in plan.seats)
      if (seat.workspaceId == id)
        if (levelOfDesk[seat.deskId] case final level?
            when siteOf.containsKey(level))
          siteOf[level],
  };
  final sites = [for (final x in s.space.sites) if (x.workspaceId == id) x];
  if (sites.isEmpty) return seated.isNotEmpty;
  return sites.every(
    (site) => seated.contains(site.id) || (site.isDefault && seated.contains(null)),
  );
}
