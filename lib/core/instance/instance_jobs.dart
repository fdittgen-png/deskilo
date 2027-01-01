// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the jobs of an installation did, as its database answers it (`jobs_state`): when each ran last, whether that went
// well, what it did and which records are stuck. The page Diagnostics and the check of the installation read the same
// answer. Pure Dart: the operator's command line reads it too.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../text/collation.dart';

/// What stands about one job, by the word the server says it with. The order is the order in which the page lists them:
/// first what somebody has to look at.
enum JobState {
  /// Its last run failed as a whole and undid everything.
  failed('failed'),

  /// It did not run for twice the time between two runs.
  late('late'),

  /// It runs, and some records cannot be done.
  stuck('stuck'),

  /// The scheduler does not know it.
  missing('missing'),

  /// Somebody switched it off in the scheduler.
  off('off'),

  /// It calls a function whose address or secret this installation did not set.
  notSetUp('not_set_up'),

  /// No run of it is on record, and there has been no time to miss one.
  neverRan('never_ran'),

  /// It runs, and nothing is stuck.
  fine('fine'),

  /// The database has no scheduler: it does not run by itself.
  noScheduler('no_scheduler'),

  /// A word this app does not know, from a newer server.
  unknown('');

  const JobState(this.code);

  /// The server's word.
  final String code;

  /// The state the server says with [code].
  static JobState of(String code) => values.firstWhere((s) => s.code == code, orElse: () => unknown);

  /// Whether somebody has to look at the job.
  bool get needsSomebody => index <= off.index;
}

/// One record a job could not do: which kind of record, its id, a word for the reason and since when.
typedef StuckRecord = ({String kind, String id, String reason, DateTime since});

/// One job of the installation.
class InstallationJob {
  const InstallationJob({
    required this.name,
    required this.state,
    this.byApp = false,
    this.lastRun,
    this.lastSuccess,
    this.failedAt,
    this.failedReason,
    this.serviceFailedAt,
    this.serviceNumber,
    this.done,
    this.doneSince,
    this.found = 0,
    this.stuck = 0,
    this.stuckSince,
    this.records = const [],
  });

  /// One job of the answer. Its name, its state and its counts must be there; a time that is not known is null.
  factory InstallationJob.read(JsonReader r) => InstallationJob(
    name: _jobName(r.string('job')),
    state: JobState.of(r.string('state')),
    byApp: r.boolOr('by_app', fallback: false),
    lastRun: r.dateTimeOrNull('last_run'),
    lastSuccess: r.dateTimeOrNull('last_success'),
    failedAt: r.dateTimeOrNull('failed_at'),
    failedReason: r.stringOrNull('failed_reason'),
    serviceFailedAt: r.dateTimeOrNull('service_failed_at'),
    serviceNumber: r.stringOrNull('service_number'),
    done: r.intOrNull('done'),
    doneSince: r.dateTimeOrNull('done_since'),
    found: r.intOrNull('found') ?? 0,
    stuck: r.intOrNull('stuck') ?? 0,
    stuckSince: r.dateTimeOrNull('stuck_since'),
    records: r.objects('items', _record),
  );

  static StuckRecord _record(JsonReader r) =>
      (kind: r.string('kind'), id: r.string('id'), reason: r.string('reason'), since: r.dateTime('since'));

  /// The name in the scheduler without the word every job of DesKilo begins with.
  final String name;

  final JobState state;

  /// Whether the app does the same work when somebody opens Finances.
  final bool byApp;

  final DateTime? lastRun, lastSuccess;

  /// When a run last failed as a whole, and a word for why; also of a job that has run well since.
  final DateTime? failedAt;
  final String? failedReason;

  /// When the server function that does this job last failed, and the number its line in the log is found by. The
  /// scheduler only hands the work over, so it calls such a run done.
  final DateTime? serviceFailedAt;
  final String? serviceNumber;

  /// How many records it did since [doneSince]; null for a job that keeps no count.
  final int? done;
  final DateTime? doneSince;

  /// How many files the sweep named and left in place, because it is set to report only.
  final int found;

  /// How many records are stuck, and since when the first of them; [records] names the first hundred.
  final int stuck;
  final DateTime? stuckSince;
  final List<StuckRecord> records;
}

/// The jobs of an installation and whether its database has a scheduler to run them.
class InstallationJobs {
  const InstallationJobs({required this.scheduler, required this.jobs, this.historySince});

  /// The server's answer; the jobs that need somebody first, then by name.
  factory InstallationJobs.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'instance_jobs_v1');
    final jobs = r.objects('jobs', InstallationJob.read)
      ..sort((a, b) => a.state != b.state ? a.state.index - b.state.index : compareNames(a.name, b.name));
    return InstallationJobs(
      scheduler: r.boolOr('scheduler', fallback: false),
      historySince: r.dateTimeOrNull('history_since'),
      jobs: jobs,
    );
  }

  /// Whether the database runs jobs by itself.
  final bool scheduler;

  /// The oldest run that was read; null when no run is on record.
  final DateTime? historySince;

  final List<InstallationJob> jobs;
}

/// The name of a job without the word every job of DesKilo begins with.
String _jobName(String job) => job.startsWith('deskilo-') ? job.substring('deskilo-'.length) : job;
