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
    DoctorWords.pushOwn => (
      title: 'Push configuration',
      detail: 'push and settlement calls go to this project (${s(0)})',
    ),
    DoctorWords.pushForeign => (
      title: 'Push and settlement calls go to another project',
      detail:
          '${s(0)}${_pad}Fix: dart run tool/instance.dart push --ref <ref>, '
          'or set push_config to this project.',
    ),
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
