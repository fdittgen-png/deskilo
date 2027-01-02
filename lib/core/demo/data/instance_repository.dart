// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/workspace/domain/instance_responsibles.dart';
import '../../../features/workspace/domain/instance_trace_report.dart';
import '../../../features/workspace/domain/instance_trace_timings.dart';
import '../../codes/dk_code.dart';
import '../../links/demo_moved_business.dart';
import '../../settings/setting_defaults.g.dart';
import 'demo_installation_jobs.dart';

/// #1829 — in-memory instance owner and delegates for tests and Demo
/// (where nobody is named: the visitor is not a Deskilo account).
class FakeInstanceRepository implements InstanceRepository {
  /// [now]: the hour of the visit, for what the jobs of the server did by then; without it the server does not say.
  FakeInstanceRepository({InstanceResponsibles? state, DateTime? now})
    : current = state ?? InstanceResponsibles.unavailable,
      jobsNow = now == null ? null : demoInstallationJobs(now),
      _now = now;

  final DateTime? _now;

  InstanceResponsibles current;
  final delegated = <String>[];
  final withdrawn = <String>[];
  int claims = 0;
  DelegationOutcome nextDelegation = DelegationOutcome.delegated;

  @override
  Future<InstanceResponsibles> responsibles() async => current;

  @override
  Future<DelegationOutcome> delegate(String email) async {
    delegated.add(email);
    return nextDelegation;
  }

  @override
  Future<bool> withdraw(String userId) async {
    withdrawn.add(userId);
    return true;
  }

  @override
  Future<bool> claim() async {
    claims++;
    return true;
  }

  /// #4416 — the reports the installation holds, newest first.
  final traceReportRows = <InstanceTraceReport>[];

  @override
  Future<List<InstanceTraceReport>> traceReports({DateTime? before, String? number}) async => [
    for (final r in traceReportRows)
      if ((before == null || r.reportedAt.isBefore(before)) && (number == null || r.supportNumber == number)) r,
  ].take(traceReportsPageSize).toList();

  /// #4731 — what the installation answers for the forms' timings.
  TimingOverview overview = TimingOverview.empty;
  final breakdowns = <String, FormBreakdown>{};

  @override
  Future<TimingOverview> timingOverview({required DateTime since}) async => overview;

  @override
  Future<FormBreakdown> formBreakdown(String route, {required DateTime since}) async =>
      breakdowns[route] ?? FormBreakdown(route: route, parts: const [], longest: const []);

  /// How full the server of the Demo is: a small server with a year of work on it. Null stands for a server that does not
  /// know these figures yet.
  InstanceCapacity? room = const InstanceCapacity(
    businesses: 12,
    limit: SettingDefaults.instanceMaxBusinesses,
    limitMin: 1,
    limitMax: 500,
    takesNew: true,
    databaseBytes: 412 * 1024 * 1024,
    people: 684,
    tables: [
      (name: 'ledger_entries', bytes: 96 * 1024 * 1024),
      (name: 'reservations', bytes: 71 * 1024 * 1024),
      (name: 'events', bytes: 52 * 1024 * 1024),
      (name: 'invoices', bytes: 33 * 1024 * 1024),
      (name: 'messages', bytes: 21 * 1024 * 1024),
      (name: 'invoice_lines', bytes: 14 * 1024 * 1024),
      (name: 'members', bytes: 6 * 1024 * 1024),
      (name: 'presence_sessions', bytes: 5 * 1024 * 1024),
      (name: 'stock_movements', bytes: 3 * 1024 * 1024),
      (name: 'setting_values', bytes: 640 * 1024),
    ],
  );

  @override
  Future<InstanceCapacity?> capacity() async => room;

  /// What the jobs of the Demo's server did; null stands for a server that does not say it yet.
  InstallationJobs? jobsNow;

  @override
  Future<InstallationJobs?> jobs() async => jobsNow;

  /// The businesses whose day is stuck; null stands for a server that does not say it yet.
  List<StuckBusiness>? stuck = const [];

  @override
  Future<List<StuckBusiness>?> stuckBusinesses() async => stuck;

  /// The other servers this one names; null stands for a server that has no such list yet.
  LinkedServers? linked = const LinkedServers(
    ownAddress: 'https://demo.deskilo.example',
    servers: ['https://werkhof.example'],
  );

  @override
  Future<LinkedServers?> linkedServers() async => linked;

  @override
  Future<LinkedServers?> setLinkedServers(List<String> servers) async =>
      linked = LinkedServers(ownAddress: linked?.ownAddress, servers: [...{...servers}]..sort());

  /// How long the business at rest has rested when the Demo starts.
  static const _resting = Duration(days: 3);

  /// What rests on the Demo's server, since some days before the visit; null stands for a server that does not say it yet.
  late List<BusinessAtRest>? resting = [
    BusinessAtRest(
      id: '5b1e0c52-8f0a-4f6e-9a35-3d1f0f6a7c11',
      name: 'Atelier Nordlicht',
      since: _today.subtract(_resting),
      reason: RestReason.movingAway,
      note: 'Last copy on Friday',
      rightsUsed: 1,
      rightLastAt: _today.subtract(const Duration(hours: 18)),
    ),
  ];

  /// The businesses the Demo's server holds beside those at rest, found by their number.
  List<BusinessLook> known = const [
    BusinessLook(id: '0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402', name: 'Studio Seeblick', hasTestRoom: true),
  ];

  @override
  Future<List<BusinessAtRest>?> businessesAtRest() async => resting;

  /// The businesses that moved away; null: a server that does not say it yet. In the Demo one moved a month ago and its
  /// owner is asked soon.
  late List<OperatorOldRecords>? moved = [
    OperatorOldRecords(
      id: '3f6d1b0e-52c4-4a87-9be1-c07d85e2a964',
      name: 'Atelier Nord',
      livesAt: demoNewServerAddress,
      movedAt: _visit.subtract(demoMovedAgo),
      asksAt: (_now ?? DateTime.utc(2099)).add(demoAskedIn),
      rows: 4812,
      files: 37,
    ),
  ];

  /// The hour a business is put to rest at: that of the visit, and one fixed day where none was given.
  DateTime get _today => _now ?? DateTime.utc(2026, 12, 4, 9);

  /// The hour of the visit; a day long past where none was given.
  DateTime get _visit => _now ?? DateTime.utc(2025, 12, 31);

  @override
  Future<List<OperatorOldRecords>?> oldRecords() async => moved;

  @override
  Future<void> askOldRecords(String id) async {
    moved = [
      for (final m in moved ?? const <OperatorOldRecords>[])
        if (m.id == id) m.asked(_visit) else m,
    ];
  }

  @override
  Future<BusinessLook?> lookAtBusiness(String business) async {
    for (final look in known) {
      if (look.id == business.trim().toLowerCase()) return look;
    }
    throw const PostgrestException(message: 'unknown', code: DkCode.dkr26, details: '{"reason": "unknown_business"}');
  }

  @override
  Future<void> restBusiness(String id, {required RestReason reason, required String note}) async {
    final look = (await lookAtBusiness(id))!;
    resting = [
      ...?resting,
      BusinessAtRest(id: look.id, name: look.name, since: _today, reason: reason, note: note),
    ];
  }

  @override
  Future<void> wakeBusiness(String id) async =>
      resting = [for (final business in resting ?? const <BusinessAtRest>[]) if (business.id != id) business];

  /// How long ago the two examples of the Demo's server were shown.
  static const _openFor = Duration(days: 12);
  static const _waitingFor = Duration(days: 2);

  /// What visitors of the Demo's server may look at: in a village in Denmark the smithy is open, the inn waits for the mill, and
  /// the mill rests and could be shown. Null: a server that does not know it yet.
  late ShownBusinesses? examples = _demoExamples(_today, openFor: _openFor, waitingFor: _waitingFor);

  @override
  Future<ShownBusinesses?> shownBusinesses() async => examples;

  @override
  Future<void> saveLookScenario(Map<String, Object?> file) async {
    final before = examples!;
    final scenario = LookScenario.fromJson(file);
    examples = before.changed(
      scenarios: [scenario, for (final s in before.scenarios) if (s.key != scenario.key) s],
    );
  }

  @override
  Future<void> showBusiness(String id, String scenario) async {
    final before = examples!;
    final business = before.couldBe.firstWhere((b) => b.id == id);
    examples = before.changed(
      shown: [
        // whoever waited for it alone is open now
        for (final b in before.shown) b.withoutWaitingFor(business.name),
        ShownBusiness(
          id: id,
          name: business.name,
          scenario: scenario,
          since: _today,
          open: true,
          owner: _exampleOwner,
        ),
      ],
      couldBe: [for (final b in before.couldBe) if (b.id != id) b],
    );
  }

  @override
  Future<void> hideBusiness(String id) async {
    final before = examples!;
    final business = before.shown.firstWhere((b) => b.id == id);
    examples = before.changed(
      shown: [for (final b in before.shown) if (b.id != id) b],
      couldBe: [...before.couldBe, ShownBusinesses.showable(id, business.name, before.scenarios)],
    );
  }

  @override
  Future<String> movePass() async => '5f0c' * 10;

  @override
  Future<InstanceCapacity?> setCapacity({required int limit, required bool takesNew}) async {
    final before = room;
    if (before == null) return null;
    return room = InstanceCapacity(
      businesses: before.businesses,
      limit: limit,
      limitMin: before.limitMin,
      limitMax: before.limitMax,
      takesNew: takesNew,
      databaseBytes: before.databaseBytes,
      people: before.people,
      tables: before.tables,
    );
  }
}

/// Whose eyes visitors of the Demo's examples look with.
const _exampleOwner = 'Mette Holm';

/// The Demo's examples on [today]: one village with three businesses, one of each kind the page tells apart.
ShownBusinesses _demoExamples(DateTime today, {required Duration openFor, required Duration waitingFor}) {
  const village = LookScenario(
    key: 'village-by-the-fjord',
    names: {
      'en': 'A village by the fjord',
      'de': 'Ein Dorf am Fjord',
      'fr': 'Un village au bord du fjord',
      'es': 'Un pueblo junto al fiordo',
      'it': 'Un villaggio sul fiordo',
    },
    firstDay: '2026-01-01',
    lastDay: '2026-06-30',
    businesses: ['Smedjen', 'Kroen', 'Møllen'],
  );
  String dayBefore(int days) =>
      DateTime(today.year, today.month, today.day - days).toIso8601String().split('T').first;
  return ShownBusinesses(
    scenarios: const [village],
    shown: [
      ShownBusiness(
        id: '7a1c4e90-3d52-4b8f-a6e1-08c5d2f79b34',
        name: 'Smedjen',
        scenario: village.key,
        since: today.subtract(openFor),
        open: true,
        owner: _exampleOwner,
        member: 'Jonas Lund',
      ),
      ShownBusiness(
        id: 'c25f0b6d-91e7-4f3a-8d04-5b7e6a1c92f8',
        name: 'Kroen',
        scenario: village.key,
        since: today.subtract(waitingFor),
        open: false,
        owner: 'Karen Dahl',
        waitsFor: const ['Møllen'],
      ),
    ],
    couldBe: [
      ShownBusinesses.showable('e8b36d17-6c04-4a95-b2f0-4d9a7c31e560', 'Møllen', const [village]),
    ],
    days: [
      (day: dayBefore(1), visitors: 14, visits: 17),
      (day: dayBefore(2), visitors: 1, visits: 1),
    ],
  );
}
