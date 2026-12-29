// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../features/workspace/domain/instance_responsibles.dart';
import '../../../features/workspace/domain/instance_trace_report.dart';
import '../../../features/workspace/domain/instance_trace_timings.dart';
import '../../settings/setting_defaults.g.dart';
import 'demo_installation_jobs.dart';

/// #1829 — in-memory instance owner and delegates for tests and Demo
/// (where nobody is named: the visitor is not a Deskilo account).
class FakeInstanceRepository implements InstanceRepository {
  /// [now]: the hour of the visit, for what the jobs of the server did by then; without it the server does not say.
  FakeInstanceRepository({InstanceResponsibles? state, DateTime? now})
    : current = state ?? InstanceResponsibles.unavailable,
      jobsNow = now == null ? null : demoInstallationJobs(now);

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
  Future<List<InstanceTraceReport>> traceReports({DateTime? before}) async => [
    for (final r in traceReportRows)
      if (before == null || r.reportedAt.isBefore(before)) r,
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
