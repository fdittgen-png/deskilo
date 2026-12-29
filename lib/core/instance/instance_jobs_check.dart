// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The doctor's question about the jobs of an installation: is there a scheduler, and is one of its jobs late, failed,
// stuck, switched off or not scheduled. Pure Dart, as every check of the doctor.
import 'dart:convert';

import 'doctor_finding.dart';
import 'instance_jobs.dart';

/// What the check of the jobs found: the first of the facts of a [DoctorWords.jobs] finding. The others are the names of
/// the jobs, a number, and for [stuck] the time since when.
enum JobCheck {
  /// The installation is older than the question.
  unanswered,

  /// The database has no scheduler. The names are those of the jobs whose work the app does when Finances is opened.
  noScheduler,

  /// Nothing needs somebody.
  fine,

  /// Jobs that did not run for twice the time between two runs.
  late,

  /// Jobs whose last run failed as a whole.
  failed,

  /// Jobs with records they cannot do; the number counts the records.
  stuck,

  /// Jobs that are switched off in the scheduler.
  off,

  /// Jobs of this version that the scheduler does not know.
  missing,
}

/// The state of the jobs in one text cell, without the records that are stuck; null where the schema predates it.
/// `query_to_xml` keeps the call from failing the probe when the function does not exist yet.
const String jobsSql = '''
select case when to_regprocedure('public.jobs_state(timestamptz,integer)') is null then null
       else (xpath('/row/j/text()', query_to_xml('select public.jobs_state(now(), 0)::text as j', false, true, '')))[1]::text
       end as jobs;
''';

/// One finding for each thing that is wrong, with the jobs it is about; one line when nothing is.
List<DoctorFinding> checkJobs(List<Map<String, Object?>> rows) {
  final cell = rows.isEmpty ? null : rows.first['jobs'];
  if (cell == null) return [_finding(DoctorLevel.warn, JobCheck.unanswered, const [], 0)];
  final answer = InstallationJobs.fromJson(cell is String ? jsonDecode(cell) : cell);
  if (!answer.scheduler) {
    return [_finding(DoctorLevel.warn, JobCheck.noScheduler, [for (final j in answer.jobs) if (j.byApp) j], answer.jobs.length)];
  }
  // a job can be late or have failed and hold stuck records too: those are named beside it
  final stuck = [for (final j in answer.jobs) if (j.stuck > 0) j];
  final found = [
    for (final (state, check) in const [
      (JobState.failed, JobCheck.failed),
      (JobState.late, JobCheck.late),
      (JobState.missing, JobCheck.missing),
      (JobState.off, JobCheck.off),
    ])
      if ([for (final j in answer.jobs) if (j.state == state) j] case final jobs when jobs.isNotEmpty)
        _finding(DoctorLevel.warn, check, jobs, jobs.length),
    if (stuck.isNotEmpty)
      _finding(
        DoctorLevel.warn,
        JobCheck.stuck,
        stuck,
        stuck.fold(0, (n, j) => n + j.stuck),
        since: [for (final j in stuck) ?j.stuckSince].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a),
      ),
  ];
  return found.isEmpty ? [_finding(DoctorLevel.ok, JobCheck.fine, const [], answer.jobs.length)] : found;
}

/// A finding about [jobs]. Its number is published where the names are not.
DoctorFinding _finding(DoctorLevel level, JobCheck check, List<InstallationJob> jobs, int number, {DateTime? since}) =>
    DoctorFinding.typed(
      level,
      DoctorWords.jobs,
      count: check == JobCheck.unanswered ? null : number,
      facts: [check, [for (final j in jobs) j.name], number, ?since],
    );
