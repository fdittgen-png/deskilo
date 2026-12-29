// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1075 — the doctor, driven by the shapes it exists to catch.
//
// Every case below is a state the live project was actually in between
// 2026-09-06 and 2026-09-10, so a passing suite here means the check
// would have spoken on the 7th instead of a member asking on WhatsApp on
// the 10th.
import 'package:deskilo/core/instance/instance_builder.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_security_checks.dart';
import 'package:deskilo/core/instance/management_api.dart';
import 'package:deskilo/core/instance/schema_compatibility.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';

/// The project as the wizard leaves it.
Map<String, Object?> healthyConfig() => {
      'site_url': InstanceAuthConfig.siteUrl,
      'uri_allow_list': InstanceAuthConfig.redirectAllowList,
      'mailer_autoconfirm': false,
    };

List<Map<String, Object?>> counts({
  int created7d = 0,
  int confirmed7d = 0,
  int stuck = 0,
  int oldestStuckHours = 0,
}) =>
    [
      {
        'created_7d': created7d,
        'confirmed_7d': confirmed7d,
        'stuck': stuck,
        'oldest_stuck_hours': oldestStuckHours,
      }
    ];

DoctorFinding named(List<DoctorFinding> all, String fragment) =>
    all.firstWhere((f) => f.title.contains(fragment));

void main() {
  _installChecks();
  _probeIsolation();
  _securityChecks();
  group('auth configuration', () {
    test('the wizard-configured project is clean', () {
      final findings = InstanceDoctor.checkAuthConfig(healthyConfig());
      expect(findings.any((f) => f.isProblem), isFalse);
    });

    test('a localhost Site URL is an ALARM, not a warning', () {
      // The exact state of the live project: the mail says
      // http://localhost:3000, which is nobody's machine.
      final findings = InstanceDoctor.checkAuthConfig({
        ...healthyConfig(),
        'site_url': 'http://localhost:3000',
      });
      final finding = named(findings, 'Site URL');
      expect(finding.level, DoctorLevel.alarm);
      expect(finding.detail, contains('http://localhost:3000'));
      expect(finding.detail, contains('tool/instance.dart auth'),
          reason: 'a finding that does not say what to do costs a second '
              'investigation');
    });

    test('a Site URL that is merely different is a warning', () {
      final findings = InstanceDoctor.checkAuthConfig({
        ...healthyConfig(),
        'site_url': 'https://example.test/',
      });
      expect(named(findings, 'Site URL').level, DoctorLevel.warn);
    });

    test('a callback missing from the allow-list is an ALARM', () {
      // Supabase refuses an unlisted redirect and substitutes the Site
      // URL — so this fails even when the client asks for the right thing.
      final findings = InstanceDoctor.checkAuthConfig({
        ...healthyConfig(),
        'uri_allow_list': 'https://fdittgen-png.github.io/deskilo/**',
      });
      final finding = named(findings, 'allow-list');
      expect(finding.level, DoctorLevel.alarm);
      expect(finding.detail, contains('deskilo://**'));
    });

    test('autoconfirm is reported either way — it is never itself a fault',
        () {
      for (final on in [true, false]) {
        final findings = InstanceDoctor.checkAuthConfig(
            {...healthyConfig(), 'mailer_autoconfirm': on});
        final finding = named(findings, 'Confirmation e-mail');
        expect(finding.level, DoctorLevel.ok);
        expect(finding.detail, contains(on ? 'ON' : 'OFF'));
      }
    });

    test('an empty config does not throw — it reports', () {
      final findings = InstanceDoctor.checkAuthConfig(const {});
      expect(findings.any((f) => f.isProblem), isTrue);
    });
  });

  group('sign-ups', () {
    test('people arriving and nobody confirming is the alarm', () {
      // 2026-09-07 to 09: three created, zero confirmed. This is the
      // invariant that broke, and the one nothing was watching.
      final findings =
          InstanceDoctor.checkSignups(counts(created7d: 3));
      final finding = named(findings, 'Nobody has confirmed');
      expect(finding.level, DoctorLevel.alarm);
      expect(finding.detail, contains('3 signed up, 0 confirmed'));
    });

    test('zero sign-ups and zero confirmations is quiet, not an alarm', () {
      // A workspace nobody joined this week is not broken.
      final findings = InstanceDoctor.checkSignups(counts());
      expect(findings.any((f) => f.isProblem), isFalse);
    });

    test('stuck accounts are counted and aged', () {
      final findings = InstanceDoctor.checkSignups(
          counts(created7d: 3, confirmed7d: 1, stuck: 3, oldestStuckHours: 72));
      final finding = named(findings, 'cannot get in');
      expect(finding.level, DoctorLevel.alarm);
      expect(finding.detail, contains('72 h'));
    });

    test('one stuck account warns; several is an alarm', () {
      expect(
        named(InstanceDoctor.checkSignups(counts(created7d: 2, confirmed7d: 1, stuck: 1)),
                'cannot get in')
            .level,
        DoctorLevel.warn,
      );
      expect(
        named(InstanceDoctor.checkSignups(counts(created7d: 5, confirmed7d: 1, stuck: 3)),
                'cannot get in')
            .level,
        DoctorLevel.alarm,
      );
    });

    test('counts that arrive as strings are read, not ignored', () {
      // The Management API returns JSON; a bigint can come back quoted,
      // and a silently-zero count is a check that says everything is fine.
      final findings = InstanceDoctor.checkSignups([
        {'created_7d': '3', 'confirmed_7d': '0', 'stuck': '3',
          'oldest_stuck_hours': '72'}
      ]);
      expect(named(findings, 'Nobody has confirmed').level, DoctorLevel.alarm);
      expect(named(findings, 'cannot get in').detail, contains('72 h'));
    });

    test('no rows is a warning, never a green tick', () {
      expect(InstanceDoctor.checkSignups(const []).single.level,
          DoctorLevel.warn);
    });
  });

  group('the report', () {
    test('a healthy project says so and flags nothing', () {
      final findings = [
        ...InstanceDoctor.checkAuthConfig(healthyConfig()),
        ...InstanceDoctor.checkSignups(counts(created7d: 2, confirmed7d: 2)),
      ];
      expect(hasProblem(findings), isFalse);
      expect(doctorReport('abc', findings), contains('healthy'));
    });

    test('the 2026-09-09 state reports every fault at once', () {
      final findings = [
        ...InstanceDoctor.checkAuthConfig({
          'site_url': 'http://localhost:3000',
          'uri_allow_list': '',
          'mailer_autoconfirm': false,
        }),
        ...InstanceDoctor.checkSignups(
            counts(created7d: 3, stuck: 3, oldestStuckHours: 72)),
      ];
      expect(hasProblem(findings), isTrue);
      final report = doctorReport('zwzbynivewivvjmripeb', findings);
      expect(report, contains('ALARM'));
      expect(report, contains('localhost:3000'));
      expect(report, contains('3 signed up, 0 confirmed'));
      expect(report, contains('need a human'));
    });
  });
}

// ---------------------------------------------------------------------
// #1245 — the install, not just the sign-in.
//
// Every check below is one the repository already makes on a database CI
// builds (#1226). An operator running DesKilo on their own Supabase has
// neither the lints nor the pgTAP suite, so the doctor asks the same
// questions of the live project.
void _installChecks() {
  Map<String, Object?> row({
    int? marker = requiredSchemaVersion,
    int tables = 55,
    String noRls = '',
    String openPolicyless = '',
    String anonDefiners = '',
    String buckets = 'avatars, floor-plans, bank-statements, invoice-originals',
  }) =>
      {
        'marker': marker,
        'tables': tables,
        'tables_without_rls': noRls,
        'open_policyless': openPolicyless,
        'anon_definers': anonDefiners,
        'buckets': buckets,
      };

  List<DoctorFinding> examine(Map<String, Object?> r) =>
      InstanceDoctor.checkInstall([r]);

  DoctorFinding named(List<DoctorFinding> fs, String needle) =>
      fs.firstWhere((f) => f.title.contains(needle));

  group('the install doctor', () {
    test('a healthy install reports no problem at all', () {
      final findings = examine(row());
      expect(findings.where((f) => f.isProblem), isEmpty,
          reason: findings.join('\n'));
    });

    test('#2833 a published anonymous read is the one definer anon may '
        'execute, and the doctor names it', () {
      final f = named(
          examine(row(anonDefiners: 'public_availability_read')),
          'Definer functions');
      expect(f.level, DoctorLevel.ok);
      expect(f.detail, contains('other than the published anonymous reads: '
          'public_availability_read'));
    });

    test('#2833 any other definer anon can execute is still an ALARM, '
        'beside a published read', () {
      final f = named(
          examine(row(
              anonDefiners: 'public_availability_read, create_reservation')),
          'callable without signing in');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, startsWith('create_reservation'));
      expect(f.detail, isNot(contains('public_availability_read')));
    });

    test('an empty project is an ALARM and says which command fixes it', () {
      final f = named(examine(row(marker: null, tables: 0)), 'Schema');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, contains('instance.dart install'));
    });

    test('#1312 — behind by three names the three, in migration numbers', () {
      final f = InstanceDoctor.checkSchema(
        [row(marker: 223)],
        required: 226,
        bundleMigrations: const [
          '0222_a.sql', '0223_b.sql', '0224_c.sql', '0225_d.sql', '0226_e.sql',
        ],
      ).single;
      expect(f.level, DoctorLevel.alarm);
      expect(f.title, 'Schema is behind');
      expect(f.detail, contains('version 223'));
      expect(f.detail, contains('behind by 3: 0224_c.sql, 0225_d.sql, 0226_e.sql'));
      expect(f.detail, isNot(contains('0223_b.sql')));
      expect(f.count, 3);
    });

    test('#1312 — a NEWER schema is fine: an older tool on a newer instance '
        'is supported, and refusing it would be the doctor causing the '
        'outage', () {
      final f = InstanceDoctor.checkSchema([row(marker: 300)], required: 226).single;
      expect(f.level, DoctorLevel.ok);
      expect(f.detail, contains('ahead'));
    });

    test('#1312 — no row count decides anything: 9001 recorded rows and no '
        'marker is still a schema without a version', () {
      final r = row(marker: null)..['migrations_applied'] = 9001;
      final f = named(examine(r), 'no version');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, contains('predates migration 0226'));
      expect(f.detail, contains('instance.dart record --ref'));
    });

    test('a table without RLS is an alarm, named', () {
      final f = named(examine(row(noRls: 'invoices, ledger_entries')), 'Row-level');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, contains('ledger_entries'));
    });

    test('a policy-less table that still grants to anon is a warning — '
        'nothing leaks today, and one create policy would', () {
      final f = named(
          examine(row(openPolicyless: 'payment_credentials')), 'no policy');
      expect(f.level, DoctorLevel.warn);
      expect(f.detail, contains('payment_credentials'));
    });

    test('a definer function callable by anon is an alarm — the EXECUTE '
        'grant is the only thing between anon and the whole database', () {
      final f = named(examine(row(anonDefiners: 'export_my_data')), 'DEFINER');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, contains('export_my_data'));
    });

    test('a missing storage bucket is an alarm, and names the one', () {
      final f = named(examine(row(buckets: 'avatars')), 'bucket');
      expect(f.level, DoctorLevel.alarm);
      expect(f.detail, contains('floor-plans'));
      expect(f.detail, isNot(contains('avatars')),
          reason: 'only the MISSING one is named');
    });

    test('no rows is an alarm on each half, because that is a project that '
        'did not answer rather than a healthy one', () {
      expect(InstanceDoctor.checkSchema(const []).single.level, DoctorLevel.alarm);
      final security = InstanceDoctor.checkSecurity(const []).single;
      expect(security.level, DoctorLevel.alarm);
      expect(security.detail, contains('nothing about RLS'));
    });
  });
}

// ---------------------------------------------------------------------
// #1314 — one question failing never silences the others.
//
// The install used to be asked in the same statement as the security
// checks, and that statement read `supabase_migrations`. On a project
// without it the query raised, `examine` returned nothing at all, and a
// real RLS problem sat behind a bookkeeping error.
void _probeIsolation() {
  group('the doctor asks each question on its own', () {
    test('a failing schema query leaves auth, sign-ups and security '
        'standing', () async {
      final api = FakeSupabaseManagement()
        ..authConfigValue = healthyConfig()
        ..failQueryContaining = 'supabase_migrations'
        ..failMessage =
            'relation "supabase_migrations.schema_migrations" does not exist'
        ..onQuery = (ref, sql) => sql == InstanceDoctor.securityHealthSql
          ? [
              {
                'tables_without_rls': 'invoices',
                'open_policyless': '',
                'anon_definers': '',
                'buckets': 'avatars, floor-plans, bank-statements, invoice-originals',
              },
            ]
          : counts(created7d: 1, confirmed7d: 1);

      final findings = await InstanceDoctor(api).examine('ref-1');

      final failed = named(findings, 'Schema query failed');
      expect(failed.level, DoctorLevel.alarm);
      expect(failed.detail, contains('does not exist'));
      expect(named(findings, 'Row-level').level, DoctorLevel.alarm,
          reason: 'the real problem is still reported');
      expect(named(findings, 'Site URL').level, DoctorLevel.ok);
      expect(named(findings, 'Sign-ups').level, DoctorLevel.ok);
    });

    test('a token that cannot read the project stops the doctor once, as '
        'the CLI reports it', () async {
      final api = FakeSupabaseManagement()
        ..authConfigValue = healthyConfig()
        ..unauthorized = true;
      await expectLater(
        InstanceDoctor(api).examine('ref-1'),
        throwsA(isA<ManagementApiException>()
            .having((e) => e.unauthorized, 'unauthorized', isTrue)),
      );
    });
  });
}

// ---------------------------------------------------------------------
// #1313 — the structural checks: a live project must carry exactly the
// policies the migrations build, storage reads must name the folder that
// owns the file, and four hardening properties that are clean today must
// stay clean. The scheduled run publishes none of those names.
void _securityChecks() {
  const expected = {
    'public.invoices.invoices_select',
    'public.members.members_select',
    'storage.objects.floor_plans_select',
  };
  List<Map<String, Object?>> live(Iterable<String> names) => [
        {'policies': names.join(',')},
      ];

  group('policy drift', () {
    test('the replay set and the project agree', () {
      final findings = checkPolicyDrift(live(expected), expected);
      expect(findings.single.level, DoctorLevel.ok);
      expect(findings.single.count, 3);
    });

    test('a policy no migration created is an alarm — the hand-made one of '
        '#1316 could not be seen any other way', () {
      final findings = checkPolicyDrift(
        live({...expected, 'storage.objects.floor_plans_read'}),
        expected,
      );
      final drift = findings.firstWhere((f) => f.title.contains('no migration'));
      expect(drift.level, DoctorLevel.alarm);
      expect(drift.detail, contains('floor_plans_read'));
      expect(drift.count, 1);
    });

    test('a policy the migrations create but the project lacks is an alarm',
        () {
      final findings = checkPolicyDrift(
        live(expected.where((p) => !p.contains('invoices'))),
        expected,
      );
      final drift = findings.firstWhere((f) => f.title.contains('missing'));
      expect(drift.level, DoctorLevel.alarm);
      expect(drift.detail, contains('invoices_select'));
    });

    test('no expected list means drift is not judged, and says so', () {
      final findings = checkPolicyDrift(live(expected), const {});
      expect(findings.single.level, DoctorLevel.warn);
      expect(findings.single.detail, contains('policies.txt'));
    });
  });

  group('storage scoping', () {
    List<Map<String, Object?>> reads(String value) => [
          {'read_policies': value},
        ];

    test('the shipped read policies name the folder that owns the file', () {
      final findings = checkStorageScoping(reads(
          "floor_plans_select :: ((bucket_id = 'floor-plans') AND "
          'is_member_of(((storage.foldername(name))[1])::uuid))'));
      expect(findings.single.level, DoctorLevel.ok);
    });

    test('a read granted by role alone is an alarm', () {
      final findings = checkStorageScoping(reads(
          "floor_plans_read :: (bucket_id = 'floor-plans'::text)"));
      expect(findings.single.level, DoctorLevel.alarm);
      expect(findings.single.detail, contains('floor_plans_read'));
      expect(findings.single.count, 1);
    });
  });

  group('the hardening guards', () {
    Map<String, Object?> row({
      String realtime = '',
      String definers = '',
      String views = '',
      String grants = '',
      String buckets = '',
    }) =>
        {
          'realtime_unprotected': realtime,
          'definers_unpinned': definers,
          'anon_views': views,
          'secret_grants': grants,
          'public_buckets': buckets,
        };

    test('the project as the migrations build it trips none of them', () {
      expect(checkGuards([row()]).where((f) => f.isProblem),
          isEmpty);
    });

    test('each guard names what it found', () {
      final cases = {
        'realtime': ('realtime_unprotected', 'ledger_entries'),
        'definer': ('definers_unpinned', 'export_my_data'),
        'view': ('anon_views', 'member_totals'),
        'secret': ('secret_grants', 'payment_credentials to anon'),
        'bucket': ('public_buckets', 'avatars'),
      };
      for (final MapEntry(value: (key, found)) in cases.entries) {
        final findings = checkGuards([row()..[key] = found]);
        final alarm = findings.firstWhere((DoctorFinding f) => f.isProblem);
        expect(alarm.level, DoctorLevel.alarm, reason: key);
        expect(alarm.detail, contains(found.split(' ').first), reason: key);
      }
    });
  });

  group('installation roles (#2561)', () {
    List<Map<String, Object?>> identity(
      Object? roles, {
      Object workspaces = 0,
      Object members = 0,
    }) =>
        [
          {'roles': roles, 'workspaces': workspaces, 'members': members},
        ];

    test('a combined installation with rows is healthy and says what it is',
        () {
      final f = checkInstallationRoles(identity(
          ['personal_home', 'workspace_host'],
          workspaces: 4, members: 12)).single;
      expect(f.level, DoctorLevel.ok);
      expect(f.title, 'Installation roles');
      expect(f.detail, contains('combined'));
      expect(f.detail, contains('4 workspaces, 12 members'));
    });

    test('a personal home with nothing operational is healthy', () {
      final f = checkInstallationRoles(identity(['personal_home'])).single;
      expect(f.level, DoctorLevel.ok);
      expect(f.detail, contains('personal home'));
    });

    test('a workspace host that is nobody\'s home is healthy', () {
      final f = checkInstallationRoles(
          identity(['workspace_host'], workspaces: 2, members: 3)).single;
      expect(f.level, DoctorLevel.ok);
      expect(f.detail, contains('workspace host'));
    });

    test('a personal home holding workspaces or members is the alarm, '
        'counted', () {
      final f = checkInstallationRoles(
          identity(['personal_home'], workspaces: '1', members: '2')).single;
      expect(f.level, DoctorLevel.alarm);
      expect(f.title, 'A personal home holds operational rows');
      expect(f.count, 3);
      expect(f.detail, contains('1 workspace, 2 members'));
    });

    test('a schema from before the roles warns and names the fix, never a '
        'green tick', () {
      final f = checkInstallationRoles(identity(null, workspaces: 1)).single;
      expect(f.level, DoctorLevel.warn);
      expect(f.title, contains('not declared'));
      expect(f.detail, contains('install --ref'));
    });

    test('a set the contract does not know is an alarm', () {
      expect(checkInstallationRoles(identity(['owner'])).single.level,
          DoctorLevel.alarm);
      expect(checkInstallationRoles(identity(const [])).single.level,
          DoctorLevel.alarm);
    });

    test('no row is an alarm: the singleton is missing', () {
      expect(checkInstallationRoles(const []).single.level, DoctorLevel.alarm);
    });
  });

  group('the public report', () {
    test('a scheduled run publishes levels, titles and counts — never a '
        'policy, a table or a function', () {
      final findings = checkPolicyDrift(
        live({...expected, 'storage.objects.floor_plans_read'}),
        expected,
      );
      final report = doctorReport('abc', findings, redacted: true);
      expect(report, contains('A policy no migration created (1)'));
      expect(report, isNot(contains('floor_plans_read')));
      expect(report, isNot(contains('invoices_select')));
      expect(doctorReport('abc', findings), contains('floor_plans_read'),
          reason: 'an operator running it locally still gets the names');
    });
  });
}
