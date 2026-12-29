// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of the installation asks for the jobs of its database: each thing that is wrong is one finding with the jobs it is
// about, nothing wrong is one line, and an installation older than the question says that it was not looked.
import 'dart:convert';

import 'package:deskilo/core/diagnostics/doctor_english.dart';
import 'package:deskilo/core/diagnostics/doctor_support.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_jobs.dart';
import 'package:deskilo/core/instance/instance_jobs_check.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';

/// One job as the server says it, in [state].
Map<String, Object?> _job(String name, String state, {bool byApp = false, int stuck = 0, String? since}) => {
  'job': 'deskilo-$name',
  'schedule': '* * * * *',
  'by_app': byApp,
  'state': state,
  'last_run': '2026-12-20T06:15:00Z',
  'last_success': '2026-12-20T06:15:00Z',
  'done': null,
  'found': 0,
  'stuck': stuck,
  'stuck_since': since,
  'items': <Object?>[],
};

/// The row the database answers with, about [jobs].
List<Map<String, Object?>> _row(List<Map<String, Object?>> jobs, {bool scheduler = true}) => [
  {'jobs': jsonEncode({'scheduler': scheduler, 'history_since': '2026-12-18T00:00:00Z', 'jobs': jobs})},
];

/// What the finding is about, and the jobs it names.
String _said(DoctorFinding f) => '${(f.facts[0] as JobCheck).name}: ${(f.facts[1] as List<String>).join(' ')}';

void main() {
  test('nothing wrong is one line; a function nobody set up and a job that has not run yet are no fault', () {
    final found = checkJobs(_row([_job('a', 'fine'), _job('b', 'not_set_up'), _job('c', 'never_ran')]));
    expect(found.single.level, DoctorLevel.ok);
    expect(_said(found.single), 'fine: ');
    expect(doctorEnglish(found.single).detail, startsWith('3 jobs, none late'));
  });

  test('each thing that is wrong is a finding of its own, with the jobs in the order of their names', () {
    final found = checkJobs(
      _row([
        _job('b', 'late'),
        _job('a', 'late'),
        _job('c', 'failed', stuck: 2, since: '2026-12-19T10:00:00Z'),
        _job('d', 'stuck', stuck: 3, since: '2026-12-17T10:00:00Z'),
        _job('e', 'off'),
        _job('f', 'missing'),
        _job('g', 'fine'),
      ]),
    );
    expect(found.every((f) => f.level == DoctorLevel.warn && f.words == DoctorWords.jobs), isTrue);
    expect([for (final f in found) _said(f)], [
      'failed: c',
      'late: a b',
      'missing: f',
      'off: e',
      'stuck: c d',
    ]);
    expect(found.last.count, 5);
    expect(found.last.facts[3], DateTime.utc(2026, 12, 17, 10));
    expect(doctorEnglish(found.last).detail, startsWith('5 since 2026-12-17 10:00 UTC in: c, d'));
  });

  test('without a scheduler the finding says how many jobs stand still and which the app does', () {
    final found = checkJobs(_row([_job('a', 'no_scheduler', byApp: true), _job('b', 'no_scheduler')], scheduler: false));
    expect(_said(found.single), 'noScheduler: a');
    expect(found.single.count, 2);
    final said = doctorEnglish(found.single);
    expect(said.title, 'The database has no scheduler');
    expect(said.detail, allOf(contains('none of its 2 jobs'), contains('pg_cron')));
  });

  test('an installation older than the question is not checked, never a crash', () {
    for (final rows in [
      <Map<String, Object?>>[],
      [
        {'jobs': null},
      ],
    ]) {
      final found = checkJobs(rows);
      expect(found.single.level, DoctorLevel.warn);
      expect(found.single.facts.first, JobCheck.unanswered);
      expect(doctorEnglish(found.single).detail, contains('update it'));
    }
  });

  test('the doctor asks it beside its other questions, and one that fails keeps the others', () async {
    List<Map<String, Object?>> answer(String ref, String sql) => sql == jobsSql ? _row([_job('a', 'late')]) : [];
    final api = FakeSupabaseManagement()..onQuery = answer;
    final found = await InstanceDoctor(api).examine('p1');
    expect(found.where((f) => f.words == DoctorWords.jobs).map(_said), ['late: a']);

    api.failQueryContaining = 'jobs_state';
    final without = await InstanceDoctor(api).examine('p1');
    expect(without.where((f) => f.words == DoctorWords.jobs), isEmpty);
    expect(without.where((f) => f.facts.contains(DoctorProbe.jobs)), hasLength(1));
    expect(without.length, greaterThan(1));
  });

  test('the file for support says only whether the jobs are well', () {
    String checks(List<Map<String, Object?>> rows) =>
        ((jsonDecode(doctorSupportBundle(checkJobs(rows), DateTime.utc(2026, 12, 20)).preview) as Map)['checks'] as Map)['jobs'] as String;
    expect(checks(_row([_job('a', 'fine')])), 'ok');
    expect(checks(_row([_job('payment-reminders', 'stuck', stuck: 1, since: '2026-12-19T10:00:00Z')])), 'attention');
    expect(checks(const []), 'unavailable');
    final file = doctorSupportBundle(checkJobs(_row([_job('payment-reminders', 'late')])), DateTime.utc(2026, 12, 20));
    expect(file.preview, isNot(contains('payment-reminders')));
  });

  test('the answer is read as it stands: those that need somebody first, an unknown word kept', () {
    final answer = InstallationJobs.fromJson(jsonDecode(_row([_job('z', 'fine'), _job('y', 'asleep'), _job('x', 'off'), _job('w', 'failed')]).first['jobs']! as String));
    expect([for (final j in answer.jobs) j.name], ['w', 'x', 'z', 'y']);
    expect(answer.jobs.last.state, JobState.unknown);
    expect(answer.historySince, DateTime.utc(2026, 12, 18));
  });
}
