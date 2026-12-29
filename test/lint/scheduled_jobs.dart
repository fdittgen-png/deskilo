// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads from the migrations which jobs the database runs by itself. Two rules use it: every job is judged for how it
// treats a record it cannot do, and every job has words on the page Diagnostics.

/// A job as the scheduler gets it: when it runs, and what it calls.
typedef ScheduledJob = ({String schedule, String command});

/// The jobs that are scheduled after these [migrations], by the name of the job, in the order of the files.
Map<String, ScheduledJob> scheduledJobs(Iterable<String> migrations) {
  final jobs = <String, ScheduledJob>{};
  // a name given by its text, or by the row of cron.job that has it
  final step = RegExp(
    r"cron\.schedule\(\s*'([^']+)'\s*,\s*'([^']*)'\s*,\s*(?:\$(\w*)\$(.*?)\$\3\$|'((?:[^']|'')*)')"
    r"|cron\.unschedule\(\s*(?:'([^']+)'|\w+\s*\)\s*from\s+cron\.job\s+where\s+jobname\s*=\s*'([^']+)')",
    dotAll: true,
  );
  for (final text in migrations) {
    final code = text.replaceAll(RegExp(r'^\s*--.*$', multiLine: true), '');
    for (final m in step.allMatches(code)) {
      final scheduled = m[1];
      if (scheduled != null) {
        jobs[scheduled] = (schedule: m[2]!, command: m[4] ?? m[5]!);
      } else {
        jobs.remove(m[6] ?? m[7]);
      }
    }
  }
  return jobs;
}
