// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #977 — the instance builder over a fake Management API: the project
// comes up after a few polls, the schema runs in order and names the
// migration that fails, the functions deploy with their JWT rule, the
// endpoint is the project's URL and publishable key.
import 'package:deskilo/core/instance/instance_builder.dart';
import 'package:deskilo/core/instance/instance_bundle.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_grants.dart';
import 'package:deskilo/core/instance/instance_jobs_check.dart';
import 'package:deskilo/core/instance/instance_security_checks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';

const _bundleJson = '''
{"schema":[{"name":"0001_a.sql","sql":"create table a(); select public.set_deskilo_schema_version(1);"},
           {"name":"0002_b.sql","sql":"create table b(); select public.set_deskilo_schema_version(2);"},
           {"name":"0003_c.sql","sql":"create table c(); select public.set_deskilo_schema_version(3);"}],
 "functions":[{"slug":"send-push","verifyJwt":true,"files":[{"name":"index.ts","content":"x"}]},
              {"slug":"stripe-webhook","verifyJwt":false,"files":[{"name":"index.ts","content":"y"}]}]}
''';

void main() {
  test('the bundle parses with its version', () {
    final bundle = parseInstanceBundle(_bundleJson);
    expect(bundle.schema.map((m) => m.name), ['0001_a.sql', '0002_b.sql', '0003_c.sql']);
    expect(bundle.schemaVersion, '0003');
    expect(bundle.functions.last.verifyJwt, isFalse);
  });

  test('create → ready after polls; schema in order; functions with their '
      'JWT rule; the endpoint', () async {
    final api = FakeSupabaseManagement()..readyAfterPolls = 2;
    final builder = InstanceBuilder(api);
    final statuses = <String>[];
    final project = await builder.createProject(
      organizationId: 'org-1',
      name: 'Pézenas',
      region: 'eu-west-3',
      databasePassword: 'pw',
      poll: Duration.zero,
      onStatus: statuses.add,
    );
    expect(project.status, 'ACTIVE_HEALTHY');
    expect(statuses, ['COMING_UP', 'COMING_UP', 'ACTIVE_HEALTHY']);

    final bundle = parseInstanceBundle(_bundleJson);
    final progress = <InstanceProgress>[];
    await builder.installSchema(project.ref, bundle, onProgress: progress.add);
    expect(
      [
        for (final sql in api.sql[project.ref]!)
          RegExp(r'create table (\w)\(\)').firstMatch(sql)!.group(1),
      ],
      ['a', 'b', 'c'],
    );
    expect(api.recorded[project.ref], ['0001', '0002', '0003'],
        reason: '#1314 — every migration is recorded as it applies');
    expect(progress.last, (done: 3, total: 3, current: ''));

    await builder.deployFunctions(project.ref, bundle);
    expect(api.deployed[project.ref]!.map((d) => '${d.slug}:${d.verifyJwt}'),
        ['send-push:true', 'stripe-webhook:false']);

    await builder.configureAuth(project.ref);
    expect(api.authPatches[project.ref]!.single['mailer_autoconfirm'], false);

    final endpoint = await builder.endpointOf(project.ref);
    expect(endpoint.url, 'https://${project.ref}.supabase.co');
    expect(endpoint.key, startsWith('sb_publishable_'));
  });

  test('a failing migration is named, with the database\'s words, and a '
      'resume skips what ran', () async {
    final api = FakeSupabaseManagement()
      ..failSqlContaining = 'table b'
      ..failMessage = 'relation "b" already exists';
    final builder = InstanceBuilder(api);
    final bundle = parseInstanceBundle(_bundleJson);
    await expectLater(
      builder.installSchema('ref-1', bundle),
      throwsA(isA<InstanceStepFailure>()
          .having((e) => e.item, 'item', '0002_b.sql')
          .having((e) => e.message, 'message', contains('already exists'))),
    );
    expect(api.sql['ref-1'], hasLength(1));
    expect(api.recorded['ref-1'], ['0001'],
        reason: 'the failed migration left no record behind');
    api.failSqlContaining = null;
    await builder.installSchema('ref-1', bundle, skip: 1);
    expect(api.sql['ref-1'], hasLength(3));
  });

  test('a project that never comes up is a failure, not a hang', () async {
    final api = FakeSupabaseManagement()..readyAfterPolls = 99;
    await expectLater(
      InstanceBuilder(api).waitUntilReady('ref-1', poll: Duration.zero, maxPolls: 3),
      throwsA(isA<InstanceStepFailure>()),
    );
  });

  test('regions and passwords', () {
    expect(defaultRegionFor('FR'), 'eu-west-3');
    expect(defaultRegionFor('DE'), 'eu-central-1');
    expect(defaultRegionFor('XX'), 'eu-west-1');
    expect(supabaseRegions.map((r) => r.code), contains('eu-west-3'));
    final pw = generateDatabasePassword();
    expect(pw, hasLength(24));
    expect(pw, matches(RegExp(r'^[A-Za-z0-9]+$')));
  });

  group('#1314 — an install records, resumes, and never runs a migration '
      'twice', () {
    test('one request carries the migration and its record, in that order',
        () {
      final sql = InstanceBuilder.recordedMigrationSql(
          (name: '0214_booking_idempotency.sql', sql: 'create table x();'));
      final migration = sql.indexOf('create table x();');
      final record = sql.indexOf(
          "values ('0214', '0214_booking_idempotency')");
      expect(migration, greaterThanOrEqualTo(0));
      expect(record, greaterThan(migration),
          reason: 'the record follows the migration inside the same '
              'transaction, so it exists exactly when the migration applied');
      expect(sql, contains('on conflict (version) do nothing'));
      expect(sql, contains('create table if not exists '
          'supabase_migrations.schema_migrations'));
    });

    test('an interrupted install resumes from what the project recorded',
        () async {
      final api = FakeSupabaseManagement()..failSqlContaining = 'table c';
      final builder = InstanceBuilder(api);
      final bundle = parseInstanceBundle(_bundleJson);
      await expectLater(builder.installSchema('ref-1', bundle),
          throwsA(isA<InstanceStepFailure>()));
      expect(api.recorded['ref-1'], ['0001', '0002']);
      expect(await builder.resumePoint('ref-1', bundle), 2);

      api.failSqlContaining = null;
      // No --skip: the project says where it stopped.
      await builder.installSchema('ref-1', bundle);
      for (final table in ['a', 'b', 'c']) {
        expect(
          api.sql['ref-1']!.where((s) => s.contains('create table $table();')),
          hasLength(1),
          reason: 'migration $table ran exactly once',
        );
      }
      expect(await builder.resumePoint('ref-1', bundle), 3);
    });

    test('a project migrated by other tooling is not resumed by guesswork',
        () async {
      final api = FakeSupabaseManagement()..foreignRecorded = 230;
      final builder = InstanceBuilder(api);
      final bundle = parseInstanceBundle(_bundleJson);
      expect(await builder.resumePoint('ref-1', bundle), isNull);
      await expectLater(
        builder.installSchema('ref-1', bundle),
        throwsA(isA<InstanceStepFailure>()
            .having((e) => e.message, 'message', contains('--skip'))),
      );
      expect(api.sql['ref-1'], isNull,
          reason: 're-running migrations on a working schema breaks it');
    });

    test('#1312 — the marker decides where an upgrade starts, whatever was '
        'recorded', () async {
      // A schema some other path applied through 0002 — the CLI, a psql
      // restore — carries its marker and no record this tooling wrote.
      final api = FakeSupabaseManagement()..markers['ref-1'] = 2;
      final builder = InstanceBuilder(api);
      final bundle = parseInstanceBundle(_bundleJson);
      expect(await builder.resumePoint('ref-1', bundle), 2);
      await builder.installSchema('ref-1', bundle);
      expect(api.sql['ref-1'], hasLength(1));
      expect(api.sql['ref-1']!.single, contains('create table c();'),
          reason: 'exactly the missing migration runs, once');
      expect(api.markers['ref-1'], 3);
      expect(await builder.resumePoint('ref-1', bundle), 3,
          reason: 'a second upgrade has nothing left to run');
    });

    test('#1312 — the marker wins over foreign bookkeeping', () async {
      final api = FakeSupabaseManagement()
        ..foreignRecorded = 230
        ..markers['ref-1'] = 1;
      final bundle = parseInstanceBundle(_bundleJson);
      expect(await InstanceBuilder(api).resumePoint('ref-1', bundle), 1);
    });

    test('record marks the migrations a project already has, running none',
        () async {
      final api = FakeSupabaseManagement();
      final builder = InstanceBuilder(api);
      final bundle = parseInstanceBundle(_bundleJson);
      expect(await builder.recordApplied('ref-1', bundle, '0002'), 2);
      expect(api.recorded['ref-1'], ['0001', '0002']);
      expect(api.sql['ref-1']!.single, isNot(contains('create table a')),
          reason: 'only the bookkeeping is written; no migration body runs');
      expect(await builder.resumePoint('ref-1', bundle), 2);
    });

    test('installed, then examined: the doctor calls the schema sound',
        () async {
      // Red before #1314: the install recorded nothing, so the doctor read
      // zero migrations and raised an alarm on every instance it built.
      final api = FakeSupabaseManagement()
        ..authConfigValue = {
          'site_url': InstanceAuthConfig.siteUrl,
          'uri_allow_list': InstanceAuthConfig.redirectAllowList,
          'mailer_autoconfirm': false,
        };
      api.onQuery = (ref, sql) {
        if (sql == InstanceDoctor.schemaHealthSql) {
          return [
            {'marker': api.markers[ref], 'tables': 3},
          ];
        }
        if (sql == InstanceDoctor.securityHealthSql) {
          return [
            {
              'tables_without_rls': '',
              'open_policyless': '',
              'anon_definers': '',
              'buckets': 'avatars, floor-plans, bank-statements, invoice-originals',
            },
          ];
        }
        // #1313 — the structural checks run in the same examine.
        if (sql == policyDriftSql) {
          return [
            {'policies': 'public.invoices.invoices_select'},
          ];
        }
        if (sql == publicGrantsSql) {
          return [
            {'line': 'deskilo_schema_version anon select'},
          ];
        }
        if (sql == jobsSql) {
          return [
            {'jobs': '{"scheduler": true, "jobs": []}'},
          ];
        }
        if (sql == pushConfigSql) {
          return [
            {'functions_url': 'https://$ref.supabase.co/functions/v1'},
          ];
        }
        if (sql == storageReadPolicySql) {
          return [
            {
              'read_policies': 'floor_plans_select :: '
                  'is_member_of(((storage.foldername(name))[1])::uuid)',
            },
          ];
        }
        if (sql == guardHealthSql) {
          return [
            {
              'realtime_unprotected': '',
              'definers_unpinned': '',
              'anon_views': '',
              'secret_grants': '',
              'public_buckets': '',
            },
          ];
        }
        // #2561 -- a fresh install is combined and hosts nothing yet.
        if (sql == installationRolesSql) {
          return [
            {
              'roles': ['personal_home', 'workspace_host'],
              'workspaces': 0,
              'members': 0,
            },
          ];
        }
        return [
          {'created_7d': 0, 'confirmed_7d': 0, 'stuck': 0, 'oldest_stuck_hours': 0},
        ];
      };
      final builder = InstanceBuilder(api);
      final bundle = parseInstanceBundle(_bundleJson);
      await builder.installSchema('ref-1', bundle);

      final findings = await InstanceDoctor(api).examine(
        'ref-1',
        required: int.parse(bundle.schemaVersion),
        bundleMigrations: [for (final m in bundle.schema) m.name],
        expectedPolicies: const {'public.invoices.invoices_select'},
        expectedGrants: const {'deskilo_schema_version anon select'},
      );
      expect(findings.where((f) => f.isProblem), isEmpty,
          reason: findings.join('\n'));
      expect(findings.firstWhere((f) => f.title == 'Schema').detail,
          contains('version 3, current'));
    });
  });

  group('#1829 — the owner claim', () {
    test('an address is stored as the database check stores it', () {
      expect(normaliseOwnerEmail('  Owner@Example.ORG '), 'owner@example.org');
      expect(normaliseOwnerEmail(''), isNull);
      expect(normaliseOwnerEmail('owner'), isNull);
      expect(normaliseOwnerEmail('owner@host'), isNull);
      expect(normaliseOwnerEmail('a b@example.org'), isNull);
    });

    test('records the claim through the operator function, quoted', () async {
      final api = FakeSupabaseManagement();
      await InstanceBuilder(api).recordOwnerClaim('ref1', "O'Brien@Example.org");
      expect(api.sql['ref1'], [
        "select public.operator_record_instance_owner_claim('o''brien@example.org');",
      ]);
    });

    test('an invalid address sends nothing', () async {
      final api = FakeSupabaseManagement();
      await expectLater(
        InstanceBuilder(api).recordOwnerClaim('ref1', 'nope'),
        throwsA(isA<InstanceStepFailure>()
            .having((e) => e.item, 'item', 'owner')),
      );
      expect(api.sql['ref1'], isNull);
    });

    test('a database refusal is a typed step failure', () async {
      final api = FakeSupabaseManagement()
        ..failSqlContaining = 'owner_claim'
        ..failMessage = 'function does not exist';
      await expectLater(
        InstanceBuilder(api).recordOwnerClaim('ref1', 'owner@example.org'),
        throwsA(isA<InstanceStepFailure>()
            .having((e) => e.message, 'message', 'function does not exist')),
      );
    });
  });

  group('#3904 — the server calls the instance\'s own functions', () {
    test('the push configuration names this project and its key', () async {
      final api = FakeSupabaseManagement();
      const ref = 'abcdefghij0123456789';
      await InstanceBuilder(api).configurePush(ref);
      expect(api.sql[ref]!.single, allOf(
        contains('insert into public.push_config'),
        contains("'https://$ref.supabase.co/functions/v1'"),
        contains("'sb_publishable_${ref}_key'"),
        contains('on conflict (id) do update'),
      ));
    });

    test('a value that is not a project reference is refused, nothing sent', () async {
      final api = FakeSupabaseManagement();
      for (final ref in ["abc'; drop table x; --", 'ABCDEFGHIJ0123456789', 'short']) {
        await expectLater(InstanceBuilder(api).configurePush(ref),
            throwsA(isA<InstanceStepFailure>()));
      }
      expect(api.sql, isEmpty);
    });

    test('the doctor names a push configuration for another project', () {
      const ref = 'abcdefghij0123456789';
      final own = checkPushConfig([
        {'functions_url': 'https://$ref.supabase.co/functions/v1'},
      ], ref: ref);
      expect(own.single.level, DoctorLevel.ok);
      final foreign = checkPushConfig([
        {'functions_url': 'https://zzzzzzzzzzzzzzzzzzzz.supabase.co/functions/v1'},
      ], ref: ref);
      expect(foreign.single.level, DoctorLevel.alarm);
      expect(foreign.single.words, DoctorWords.pushForeign);
      expect(foreign.single.detail, contains('zzzzzzzzzzzzzzzzzzzz.supabase.co'));
      expect(checkPushConfig(const [], ref: ref).single.level, DoctorLevel.alarm);
    });
  });
}
