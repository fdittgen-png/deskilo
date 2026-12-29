// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every job the migrations schedule stands on the list of supabase/tests/database/1501_every_job_is_judged.sql: it goes
// on after a record that cannot be done, with the pgTAP file that shows it, or it needs none, with the reason. The pgTAP
// file asks the scheduler of a database; this test reads the migrations, so a new job is seen without a database.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _tests = 'supabase/tests/database';
const _list = '$_tests/1501_every_job_is_judged.sql';

/// The commands of the jobs that are scheduled after these migrations, by the name of the job, in the order of the files.
Map<String, String> scheduledJobs(Iterable<String> migrations) {
  final jobs = <String, String>{};
  // a name given by its text, or by the row of cron.job that has it
  final step = RegExp(
    r"cron\.schedule\(\s*'([^']+)'\s*,\s*'[^']*'\s*,\s*(?:\$(\w*)\$(.*?)\$\2\$|'((?:[^']|'')*)')"
    r"|cron\.unschedule\(\s*(?:'([^']+)'|\w+\s*\)\s*from\s+cron\.job\s+where\s+jobname\s*=\s*'([^']+)')",
    dotAll: true,
  );
  for (final text in migrations) {
    final code = text.replaceAll(RegExp(r'^\s*--.*$', multiLine: true), '');
    for (final m in step.allMatches(code)) {
      final scheduled = m[1];
      if (scheduled != null) {
        jobs[scheduled] = m[3] ?? m[4]!;
      } else {
        jobs.remove(m[5] ?? m[6]);
      }
    }
  }
  return jobs;
}

/// The lines of the list: the job, whether it goes on, and the test or the reason.
Map<String, ({bool goesOn, String because})> judgedJobs(String list) => {
  for (final m in RegExp(
    r"^\s*\('([^']+)', '(goes_on|needs_none)', '((?:[^']|'')*)'\)[,;]",
    multiLine: true,
  ).allMatches(list))
    m[1]!: (goesOn: m[2] == 'goes_on', because: m[3]!),
};

/// What is wrong with the list, in words that say what to do.
List<String> faults(
  Map<String, String> jobs,
  Map<String, ({bool goesOn, String because})> judged,
  String? Function(String file) testText,
) => [
  for (final MapEntry(key: job, value: command) in jobs.entries)
    if (judged[job] == null)
      '$job stands on no list: let it take each record in a savepoint of its own and keep what fails with '
          'maintenance_run_keep, then add it to $_list with goes_on and its test, or with needs_none and the reason'
    else if (judged[job]!.goesOn)
      if (testText(judged[job]!.because) case final text?) ...[
        // what the job calls stands in the test that is said to show it
        if (!RegExp(r'public\.(\w+)\(').allMatches(command).any((m) => text.contains(m[1]!)))
          '$job: ${judged[job]!.because} does not call what the job runs: name the test that shows it goes on',
      ] else
        '$job: ${judged[job]!.because} is not in $_tests: name the test that shows it goes on',
  for (final job in judged.keys)
    if (!jobs.containsKey(job)) '$job is scheduled no more: take its line out of $_list',
];

void main() {
  final migrations =
      filesWithExtension('supabase/migrations', '.sql').toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final texts = [for (final f in migrations) f.readAsStringSync()];

  test('every job the migrations schedule is on the list, and the list names no other', () {
    final jobs = scheduledJobs(texts);
    expect(jobs, isNotEmpty);
    // a schedule this test cannot read would go unjudged
    final calls = texts.expand((t) => RegExp(r'^[^\n]*cron\.schedule\(', multiLine: true).allMatches(t)).where((m) => !m[0]!.trim().startsWith('--'));
    final named = texts.expand((t) => RegExp(r"^[^\n]*cron\.schedule\(\s*'[^']+'", multiLine: true).allMatches(t)).where((m) => !m[0]!.trim().startsWith('--'));
    expect(named.length, calls.length, reason: 'a job is scheduled by its name, written out');
    expect(
      faults(jobs, judgedJobs(File(_list).readAsStringSync()), (file) {
        final test = File('$_tests/$file');
        return test.existsSync() ? test.readAsStringSync() : null;
      }),
      isEmpty,
    );
  });

  test('a job on neither list, one without its test and one that is gone are named', () {
    final jobs = scheduledJobs([
      r"select cron.schedule('a', '* * * * *', $job$select public.a_tick()$job$);",
      r"select cron.schedule('b', '* * * * *', 'select public.b_tick()');",
      r"select cron.schedule('c', '* * * * *', $job$select public.c_tick()$job$);",
      r"select cron.schedule('d', '* * * * *', $job$select public.d_tick()$job$);",
      r"perform cron.unschedule(jobid) from cron.job where jobname = 'd';",
      r"-- select cron.schedule('e', '* * * * *', $job$select public.e_tick()$job$);",
    ]);
    expect(jobs.keys, ['a', 'b', 'c']);
    final found = faults(
      jobs,
      judgedJobs("  ('b', 'goes_on', '1_b.sql'),\n  ('c', 'goes_on', '2_c.sql'),\n  ('d', 'needs_none', 'x');"),
      (file) => file == '1_b.sql' ? 'nothing of it' : null,
    );
    expect(found, hasLength(4));
    expect(found[0], startsWith('a stands on no list'));
    expect(found[1], contains('does not call what the job runs'));
    expect(found[2], contains('is not in'));
    expect(found[3], startsWith('d is scheduled no more'));
  });
}
