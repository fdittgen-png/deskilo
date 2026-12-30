// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3489 -- the instance doctor's English, in one place: what the operator's
// command line (`tool/instance.dart doctor`) and the support bundle print for
// a typed finding. The panel words the same findings from the ARB catalogue
// (`instanceDoctor*`) in the member's language; the core of the checks holds
// facts and no sentence. Pure Dart: the command line cannot load the
// Flutter localizations.
import 'package:intl/intl.dart';

import '../instance/doctor_finding.dart';
import '../instance/instance_jobs_check.dart';
import '../instance/instance_security_checks.dart' show heldInEnglish;

/// The report footer when nothing is wrong.
const String doctorHealthyEnglish = 'Everything checked is healthy.';

/// The report footer when [problems] findings need a person.
String doctorNeedsHumanEnglish(int problems) => Intl.plural(
  problems,
  one: '$problems finding needs a human.',
  other: '$problems findings need a human.',
  locale: 'en',
);

/// The name of a probe, as the operator reads it.
String _probeEnglish(DoctorProbe probe) => switch (probe) {
  DoctorProbe.auth => 'Auth configuration',
  DoctorProbe.signups => 'Sign-ups',
  DoctorProbe.schema => 'Schema',
  DoctorProbe.security => 'Security',
  DoctorProbe.policies => 'Policies',
  DoctorProbe.grants => 'Read and write rights',
  DoctorProbe.storage => 'Storage scoping',
  DoctorProbe.hardening => 'Hardening',
  DoctorProbe.roles => 'Installation roles',
  DoctorProbe.push => 'Push configuration',
  DoctorProbe.appUrl => 'App address of the functions',
  DoctorProbe.factDelivery => 'Membership fact delivery',
  DoctorProbe.jobs => 'Jobs of the database',
  DoctorProbe.movedBack => 'Businesses that moved',
};

const String _install =
    '        Fix: dart run tool/instance.dart install --ref <ref>';
const String _pad = '\n        ';

/// #3916 -- the fix for the app address of the functions.
const String _appUrlFix =
    '${_pad}Fix: dart run tool/instance.dart auth --ref <ref> '
    '--site-url <web base of the app>';

/// #3904 — a sign-in warning's detail: the value as reported, and the fix.
String _authFix(List<Object> facts) =>
    'is  ${facts[0]}${_pad}Fix: ${facts[1]}';

/// The title and detail of a finding about the app address of the functions:
/// it is missing, or it names another app. [names] are the functions.
({String title, String detail}) _appUrlEnglish(
  DoctorWords words,
  Object names,
) => words == DoctorWords.appUrlMissing
    ? (
        title: 'The functions that link back to the app have no app address',
        detail: '$names$_appUrlFix',
      )
    : (
        title: "The app address of the functions is not this instance's web base",
        detail: '$names$_appUrlFix',
      );

/// The title and detail of a finding about the read and write rights; [f] is
/// a [GrantCheck] and what it found.
({String title, String detail}) _grantsEnglish(List<Object> f) =>
    switch (f[0] as GrantCheck) {
      GrantCheck.skipped => (
        title: 'Read and write rights not checked',
        detail:
            'the expected list is empty — assets/instance/grants.txt was not '
            'read, so the rights cannot be compared',
      ),
      GrantCheck.unanswered => (
        title: 'The read and write rights were not answered',
        detail: 'the server named no right at all, so nothing is known about them',
      ),
      GrantCheck.match => (
        title: 'Read and write rights match the migrations',
        detail: '${f[1]} rights, exactly those the migrations give',
      ),
      GrantCheck.missing => (
        title: 'A read or write right is missing',
        detail:
            '${f[1]}${_pad}The migrations give it and this server lacks it: a '
            'page that needs it is refused. A new migration gives it again.',
      ),
      GrantCheck.additional => (
        title: 'A read or write right no migration gives',
        detail:
            '${f[1]}${_pad}No other installation has it. Write the migration '
            'that gives it, or take it back.',
      ),
    };

/// The title and detail of a finding about what the database says of itself: its jobs, or a business that came back.
({String title, String detail}) _databaseEnglish(DoctorWords words, List<Object> f) => words == DoctorWords.jobs ? _jobsEnglish(f) : _movedBackEnglish(f);

/// The title and detail of a finding about a business that moved and is here again; [f] is its name, its address now and whether it is at
/// rest here. The name stands in the detail alone: a scheduled run publishes the titles.
({String title, String detail}) _movedBackEnglish(List<Object> f) => (
  title: 'A business that moved is here again',
  detail:
      '${f[0]} lives at ${f[1]} now; a restored backup brought its old records back.$_pad'
      '${f[2] == true ? 'It stays at rest here, and its owner is asked again before they are deleted.' : 'It is put to rest in the coming night. Until then, what is entered here is missing on the new server.'}',
);

/// The title and detail of a finding about the jobs of the database; [f] is a [JobCheck], the names of the jobs, a number
/// and the time since when. The command line names the jobs as the scheduler does, without deskilo-.
({String title, String detail}) _jobsEnglish(List<Object> f) {
  final names = (f[1] as List<String>).join(', ');
  final n = f[2] as int;
  String jobs(String one, String other) => Intl.plural(n, one: one, other: other, locale: 'en');
  final since = f.length > 3 ? ' since ${(f[3] as DateTime).toUtc().toIso8601String().substring(0, 16).replaceFirst('T', ' ')} UTC' : '';
  const page = 'In the app: Diagnostics, Jobs.';
  return switch (f[0] as JobCheck) {
    JobCheck.unanswered => (
      title: 'The jobs of the database not checked',
      detail: 'this installation is older than the question; update it, and the check says how its jobs run',
    ),
    JobCheck.noScheduler => (
      title: 'The database has no scheduler',
      detail:
          'none of its $n jobs runs by itself. When somebody opens Finances, the app does the work of: $names. '
          'Nothing does the others.${_pad}Fix: switch pg_cron on in the dashboard of the database, then schedule '
          'the jobs with the line of the handbook, "The jobs of the installation".',
    ),
    JobCheck.fine => (title: 'Jobs of the database', detail: '$n jobs, none late, failed, switched off or stuck'),
    JobCheck.late => (
      title: jobs('A job of the database is late', 'Jobs of the database are late'),
      detail: '$names${_pad}No run for twice the time between two runs. Is the scheduler (pg_cron) running? $page',
    ),
    JobCheck.failed => (
      title: jobs('A job of the database failed at its last run', 'Jobs of the database failed at their last run'),
      detail: '$names${_pad}The whole run was undone. The log of the database has the error. $page',
    ),
    JobCheck.stuck => (
      title: jobs('A record is stuck in a job', 'Records are stuck in the jobs'),
      detail: '$n$since in: $names${_pad}The job tries them again at every run. $page',
    ),
    JobCheck.off => (
      title: jobs('A job of the database is switched off', 'Jobs of the database are switched off'),
      detail: '$names${_pad}Fix: switch it on again in the scheduler, unless you meant it.',
    ),
    JobCheck.missing => (
      title: jobs('A job of the database is not scheduled', 'Jobs of the database are not scheduled'),
      detail: '$names${_pad}Fix: the line of the handbook, "The jobs of the installation", schedules what is missing.',
    ),
  };
}

/// The title and detail of a finding about where the push and settlement calls go: [url] is this project or another one.
({String title, String detail}) _pushEnglish(DoctorWords words, Object url) => words == DoctorWords.pushOwn
    ? (title: 'Push configuration', detail: 'push and settlement calls go to this project ($url)')
    : (
        title: 'Push and settlement calls go to another project',
        detail:
            '$url${_pad}Fix: dart run tool/instance.dart push --ref <ref>, '
            'or set push_config to this project.',
      );

/// The title and detail of a typed [finding].
({String title, String detail}) doctorEnglish(DoctorFinding finding) {
  final f = finding.facts;
  int n(int i) => f[i] as int;
  String s(int i) => '${f[i]}';
  return switch (finding.words!) {
    DoctorWords.probeFailed => (
      title: '${_probeEnglish(f[0] as DoctorProbe)} query failed',
      detail:
          'Supabase answered ${n(1)}: ${s(2)}${_pad}The other checks ran '
          'without it.',
    ),
    DoctorWords.signupsNobodyConfirmed => (
      title: 'Nobody has confirmed in seven days',
      detail:
          '${n(0)} signed up, 0 confirmed. Sign-up is not merely slow — no '
          'one has completed it.${_pad}Check the Site URL above first: that '
          'is what the mail links to.',
    ),
    DoctorWords.schemaNoVersion => (
      title: 'Schema has no version',
      detail:
          '${n(0)} tables exist, but no schema version: this instance '
          'predates migration 0226, so it is behind an app that needs '
          '${n(1)}. The install upgrades it from what it recorded.\n'
          '$_install\n'
          '        If it cannot tell where to resume, first: '
          'dart run tool/instance.dart record --ref <ref> --through <NNNN>',
    ),
    DoctorWords.policyDriftSkipped => (
      title: 'Policy drift not checked',
      detail:
          'the expected list is empty — assets/instance/policies.txt was '
          'not read, so drift cannot be judged',
    ),
    DoctorWords.policiesMatch => (
      title: 'Policies match the migrations',
      detail:
          '${n(0)} policies, exactly the set the migrations create',
    ),
    DoctorWords.grants => _grantsEnglish(f),
    DoctorWords.storageScoped => (
      title: 'Storage reads are scoped',
      detail:
          '${n(0)} read policies, each naming the folder that owns the file',
    ),
    DoctorWords.guardRealtime => (
      title: 'A realtime-published table is unprotected',
      detail:
          '${s(0)}${_pad}Realtime replays row changes to subscribers through '
          'the same policies; a table without them publishes to everyone.',
    ),
    DoctorWords.guardDefiner => (
      title: 'A SECURITY DEFINER function has no fixed search_path',
      detail:
          '${s(0)}${_pad}It runs as the owner; an unpinned search_path lets a '
          'caller decide which table its unqualified names mean.',
    ),
    DoctorWords.guardAnonView => (
      title: 'A view readable by anon runs as its owner',
      detail:
          '${s(0)}${_pad}Without security_invoker the view reads with the '
          'owner rights and bypasses the policies of the tables under it.',
    ),
    DoctorWords.guardSecretGrants => (
      title: 'A table holding secrets grants to an API role',
      detail:
          '${s(0)}${_pad}Payment and e-invoice credentials, push configuration '
          'and badge attempts are read by the server, never by a client.',
    ),
    DoctorWords.guardPublicBucket => (
      title: 'A storage bucket is public',
      detail:
          '${s(0)}${_pad}A public bucket serves every object to anyone with '
          'the URL, whatever the policies say.',
    ),
    DoctorWords.rolesUndeclared => (
      title: 'Installation roles not declared',
      detail:
          'the schema predates the roles column; the installation behaves as '
          'combined (personal home and workspace host) — '
          '${heldInEnglish(n(0), n(1))}.\n$_install',
    ),
    DoctorWords.rolesUnknown => (
      title: 'Installation roles are not a known set',
      detail:
          '${s(0)}${_pad}Only personal_home and workspace_host exist; '
          'operator_set_installation_roles writes a valid set.',
    ),
    DoctorWords.factBacklog => (
      title: 'Membership facts wait longer than a refresh period',
      detail:
          '${n(0)} of ${n(1)} waiting facts are older than one refresh period; ${n(2)} '
          'relationships are live and one period delivers ${n(3)}.$_pad'
          'Fix: raise federation.fact_drain_batch (or lengthen the refresh period) '
          'so that batch x period / 60 exceeds the live relationships.',
    ),
    DoctorWords.jobs || DoctorWords.movedBack => _databaseEnglish(finding.words!, f),
    DoctorWords.pushOwn || DoctorWords.pushForeign => _pushEnglish(finding.words!, f[0]),
    DoctorWords.appUrlMissing ||
    DoctorWords.appUrlForeign => _appUrlEnglish(finding.words!, f[0]),
    DoctorWords.authBaseline => (
      title: 'Sign-in baseline',
      detail:
          'codes last at most an hour, passwords have at least ${n(0)} '
          'characters, a password change asks to sign in again',
    ),
    DoctorWords.authCodesLong => (
      title: 'Sign-in codes last longer than an hour',
      detail: _authFix(f),
    ),
    DoctorWords.authPasswordShort => (
      title: 'Passwords may be shorter than ${n(2)} characters',
      detail: _authFix(f),
    ),
    DoctorWords.authReauthOff => (
      title: 'A password change does not ask to sign in again',
      detail: _authFix(f),
    ),
    DoctorWords.stuckAccounts || DoctorWords.installationHeld => (
      title: '',
      detail: '',
    ),
  };
}
