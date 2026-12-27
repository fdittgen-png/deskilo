// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The instance builder from a terminal (#977) — the same steps the
// in-app wizard runs, for people who prefer a shell:
//
//   dart run tool/instance.dart orgs     --token <personal access token>
//   dart run tool/instance.dart create   --token … --org <organisation id> --name <project name> [--region eu-west-3] [--site-url <app URL>]
//   dart run tool/instance.dart install  --token … --ref <project ref> [--skip N] [--site-url <app URL>]
//   dart run tool/instance.dart record   --token … --ref <project ref> --through NNNN
//   dart run tool/instance.dart doctor   --token … --ref <project ref> [--public | --support-json] [--site-url <app URL>]
//   dart run tool/instance.dart auth     --token … --ref <project ref> [--site-url <app URL>]
//   dart run tool/instance.dart push     --token … --ref <project ref>
//   dart run tool/instance.dart doctor   --token … --ref <project ref>
//   dart run tool/instance.dart db-admins --token … --ref <ref> list | grant --email E [--review-only] [--apply] | revoke --email E [--apply]
//   dart run tool/instance.dart enrol --token … --ref <personal home> list | add --workspace-ref W [--not-accepting] [--apply] | revoke --installation UUID [--apply]
//   #2562 C2a — the personal home's operator enrols a workspace
//   installation; see tool/instance/enrol.dart.
//
//   dart run tool/instance.dart federation-stage --auth-url <exact Auth URL> --issuer <canonical issuer> --client-id <identity client> [--apply]
//   Uses DESKILO_TARGET_AUTH_ADMIN_KEY and DESKILO_FEDERATION_CLIENT_SECRET;
//   stages a DISABLED provider only, without changing the app Site URL.
//   dart run tool/instance.dart federation-hook --ref <canonical project> [--apply]
//   Uses SUPABASE_ACCESS_TOKEN; verifies the installed identity hook and reads
//   back Auth configuration. Refuses to replace any other custom token hook.
//   dart run tool/instance.dart mcp-inspect|mcp-enable|mcp-pilot|mcp-disable|mcp-reset --ref R …
//   #1633 — controlled MCP activation, rollback and recovery; see
//   tool/instance/mcp_activation.dart. Secrets from the environment only.
//
// `create` makes the project, waits for it, installs the schema and the
// functions from the repository (not the asset — the repository is the
// source), applies the sign-in settings and prints the endpoint.
// `install` does the same on an existing project. `auth` applies ONLY
// the sign-in settings (and, from the same web base, #3916, the functions'
// `DESKILO_APP_URL`): an instance created before the wizard (#977)
// still carries Supabase's default Site URL, `http://localhost:3000`,
// and every confirmation e-mail it sends points at a server the new
// member does not run (#1050). Reinstalling the schema to repair one
// setting would be absurd, so this is the door for it. `push` (#3904)
// sets the row the server's push and settlement calls read to this
// project's own functions, as `install` does. The token is
// read from --token or the SUPABASE_ACCESS_TOKEN environment variable.
// Without --site-url, CLI and native setup retain the legacy Pages default;
// supply the deployed web base explicitly for GoDaddy or a custom host.
//
// `doctor` (#1075) reads a live project and says whether people can
// actually sign in: Site URL and redirect allow-list against
// InstanceAuthConfig, whether confirmation mail is even being sent, how
// many accounts are stuck unconfirmed, and whether ANYBODY has confirmed
// in the last seven days. It exits 1 when something needs a human, so a
// schedule can act on it. It writes nothing. Since #2561 it also prints
// the installation's roles (personal home, workspace host or combined)
// beside the rows it holds, and alarms on a personal home that holds
// workspaces.
import 'dart:io';

import 'package:deskilo/core/instance/app_url_setting.dart';
import 'package:deskilo/core/instance/instance_builder.dart';
import 'package:deskilo/core/instance/instance_bundle.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_grants.dart';
import 'package:deskilo/core/instance/instance_policy_parser.dart';
import 'package:deskilo/core/instance/management_api.dart';

import 'build_instance.dart';
import 'instance/db_admins.dart';
import 'instance/enrol.dart';
import 'instance/federation.dart';
import 'instance/federation_hook.dart';
import 'instance/mcp_activation.dart';
import 'instance/support_doctor.dart';

// Dart ignores what `main` returns; the exit code is set here.
Future<void> main(List<String> argv) async => exitCode = await run(argv);

Future<int> run(List<String> argv, {
  SupabaseManagement? apiOverride,
  InstanceBundle Function()? bundleLoader,
  void Function(List<DoctorFinding>)? onDoctorFindings,
}) async {
  if (mcpCommands.contains(argv.firstOrNull)) return runMcp(argv);
  if (argv.firstOrNull == 'federation-hook') {
    return runFederationHook(argv.skip(1).toList());
  }
  if (argv.firstOrNull == 'federation-stage') {
    return runFederationStage(argv.skip(1).toList());
  }
  final args = _Args(argv);
  final token = args.option('token') ?? Platform.environment['SUPABASE_ACCESS_TOKEN'];
  if (args.command.isEmpty || token == null || token.isEmpty) {
    stderr.writeln('usage: dart run tool/instance.dart orgs|create|install|record|auth|push|doctor|db-admins|enrol --token … [--org … --name … --region … --ref … --skip N --through NNNN --site-url …]');
    return 2;
  }
  Map<String, Object?>? authPatch;
  final requestedSite = args.option('site-url');
  if (requestedSite != null) {
    try {
      authPatch = InstanceAuthConfig.patchForWebBase(Uri.parse(requestedSite));
    } on FormatException {
      stderr.writeln('site-url must be a valid web application URL');
      return 2;
    } on ArgumentError {
      stderr.writeln('site-url must be a valid web application URL');
      return 2;
    }
  }
  final api = apiOverride ?? DioSupabaseManagement(token);
  final loadBundle = bundleLoader ??
      () => parseInstanceBundle(encodeInstanceBundle(buildInstanceBundle('.')));
  final builder = InstanceBuilder(api);
  try {
    switch (args.command) {
      case 'orgs':
        for (final o in await api.listOrganizations()) {
          stdout.writeln('${o.id}  ${o.name}');
        }
        for (final p in await api.listProjects()) {
          stdout.writeln('  project ${p.ref}  ${p.name}  ${p.region}  ${p.status}');
        }
        return 0;
      case 'create':
        final org = args.option('org');
        final name = args.option('name');
        if (org == null || name == null) {
          stderr.writeln('create needs --org and --name');
          return 2;
        }
        final password = generateDatabasePassword();
        stdout.writeln('database password (keep it): $password');
        final project = await builder.createProject(
          organizationId: org,
          name: name,
          region: args.option('region') ?? 'eu-west-1',
          databasePassword: password,
          onStatus: (s) => stdout.writeln('project: $s'),
        );
        return await _install(builder, project.ref, 0, authPatch: authPatch, bundle: loadBundle());
      case 'install':
        final ref = args.option('ref');
        if (ref == null) {
          stderr.writeln('install needs --ref');
          return 2;
        }
        await builder.waitUntilReady(ref, onStatus: (s) => stdout.writeln('project: $s'));
        // #1314 — without --skip the install resumes from what the
        // project recorded.
        final skip = args.option('skip');
        return await _install(builder, ref, skip == null ? null : int.tryParse(skip) ?? 0, authPatch: authPatch, bundle: loadBundle());
      case 'record':
        final ref = args.option('ref');
        final through = args.option('through');
        if (ref == null || through == null || !RegExp(r'^\d{4}$').hasMatch(through)) {
          stderr.writeln('record needs --ref and --through NNNN: the last '
              'migration the project already has');
          return 2;
        }
        final bundle = loadBundle();
        final count = await builder.recordApplied(ref, bundle, through);
        stdout.writeln('recorded $count migrations through $through as applied '
            'on $ref — nothing was run');
        return 0;
      case 'auth':
        final ref = args.option('ref');
        if (ref == null) {
          stderr.writeln('auth needs --ref');
          return 2;
        }
        await builder.configureAuth(ref, authPatch: authPatch);
        await builder.configureAppUrl(ref, authPatch: authPatch);
        final appliedAuth = authPatch ?? InstanceAuthConfig.patch;
        stdout
          ..writeln('site URL:      ${appliedAuth['site_url']}')
          ..writeln('redirect URLs: ${appliedAuth['uri_allow_list']}')
          ..writeln('$appUrlSetting set on the functions of $ref')
          ..writeln('sign-in settings applied to $ref');
        return 0;
      case 'push':
        final ref = args.option('ref');
        if (ref == null) {
          stderr.writeln('push needs --ref');
          return 2;
        }
        await builder.configurePush(ref);
        stdout.writeln('push and settlement calls go to $ref');
        return 0;
      case 'doctor':
        final ref = args.option('ref');
        if (ref == null || ref.isEmpty) {
          stderr.writeln('doctor needs --ref');
          return 2;
        }
        if (args.flag('support-json')) {
          final evidence = await loadSupportEvidence();
          return await runSupportDoctor(() async {
            final policies = File(instancePoliciesAssetPath);
            final bundle = loadBundle();
            return InstanceDoctor(api, expectedAuth: authPatch).examine(ref,
                required: int.parse(bundle.schemaVersion),
                bundleMigrations: [for (final m in bundle.schema) m.name],
                expectedPolicies: policies.existsSync()
                    ? parseInstancePolicies(policies.readAsStringSync()) : const {},
                expectedGrants: _expectedGrants());
          }, evidence: evidence);
        }
        // #1313 — the expected policies come from the file CI's replay
        // writes; without it drift simply is not judged.
        final policiesFile = File(instancePoliciesAssetPath);
        // #1312 — the version is judged against the migrations this
        // checkout would install, in numbers, and names what is missing.
        final bundle = loadBundle();
        final findings = await InstanceDoctor(api, expectedAuth: authPatch).examine(
          ref,
          required: int.parse(bundle.schemaVersion),
          bundleMigrations: [for (final m in bundle.schema) m.name],
          expectedPolicies: policiesFile.existsSync()
              ? parseInstancePolicies(policiesFile.readAsStringSync())
              : const {},
          expectedGrants: _expectedGrants(),
        );
        onDoctorFindings?.call(findings);
        // A run whose log is public publishes counts, never names.
        stdout.write(doctorReport(ref, findings,
            redacted: args.option('public') != null));
        // Exit 1 on a finding so a schedule can act without parsing text.
        return hasProblem(findings) ? 1 : 0;
      case 'db-admins':
        final ref = args.option('ref');
        if (ref == null) {
          stderr.writeln('db-admins needs --ref');
          return 2;
        }
        return await runDbAdmins(api,
            ref: ref,
            action: args.positional ?? 'list',
            email: args.option('email'),
            reviewOnly: args.flag('review-only'),
            apply: args.flag('apply'));
      case 'enrol':
        final ref = args.option('ref');
        if (ref == null) {
          stderr.writeln('enrol needs --ref with the personal home\'s project ref');
          return 2;
        }
        return await runEnrol(api,
            ref: ref,
            action: args.positional ?? 'list',
            workspaceRef: args.option('workspace-ref'),
            installation: args.option('installation'),
            accepting: !args.flag('not-accepting'),
            apply: args.flag('apply'));
      default:
        stderr.writeln('unknown command ${args.command}');
        return 2;
    }
  } on InstanceStepFailure catch (e) {
    stderr.writeln('stopped at ${e.item}: ${e.message}');
    return 1;
  } on ManagementApiException catch (e) {
    stderr.writeln('Supabase answered ${e.status}: ${e.message}');
    return 1;
  }
}

/// The rights the migrations give, from the list the replay wrote; empty when
/// this checkout has none, and the doctor then says that it compared nothing.
Set<String> _expectedGrants() {
  final file = File(instanceGrantsAssetPath);
  return file.existsSync()
      ? parseInstanceGrants(file.readAsStringSync())
      : const {};
}

Future<int> _install(InstanceBuilder builder, String ref, int? skip,
    {Map<String, Object?>? authPatch, required InstanceBundle bundle}) async {
  stdout.writeln('schema: ${bundle.schema.length} migrations '
      '(${skip == null ? 'resuming after the schema version, or what the project recorded' : 'skipping $skip'})');
  await builder.installSchema(ref, bundle, skip: skip, onProgress: (p) {
    if (p.current.isNotEmpty) stdout.writeln('  ${p.done + 1}/${p.total} ${p.current}');
  });
  await builder.configurePush(ref);
  stdout
    ..writeln('push: calls go to $ref')
    ..writeln('functions: ${bundle.functions.length}');
  await builder.deployFunctions(ref, bundle, onProgress: (p) {
    if (p.current.isNotEmpty) stdout.writeln('  ${p.done + 1}/${p.total} ${p.current}');
  });
  await builder.configureAuth(ref, authPatch: authPatch);
  await builder.configureAppUrl(ref, authPatch: authPatch);
  stdout.writeln('functions: $appUrlSetting is set');
  final endpoint = await builder.endpointOf(ref);
  stdout
    ..writeln('ready: ${endpoint.url}')
    ..writeln('publishable key: ${endpoint.key}')
    ..writeln('deskilo://server?url=${Uri.encodeQueryComponent(endpoint.url)}&key=${Uri.encodeQueryComponent(endpoint.key)}');
  return 0;
}

class _Args {
  _Args(List<String> argv) {
    command = argv.firstOrNull ?? '';
    for (var i = 1; i < argv.length; i++) {
      final a = argv[i];
      if (a.startsWith('--') && _flags.contains(a.substring(2))) {
        _options[a.substring(2)] = 'true';
      } else if (a.startsWith('--')) {
        _options[a.substring(2)] = i + 1 < argv.length ? argv[++i] : '';
      } else {
        positional ??= a;
      }
    }
  }

  /// Options that take no value.
  static const _flags = {'apply', 'review-only', 'support-json', 'not-accepting'};
  String? positional;
  bool flag(String name) => _options[name] == 'true';
  late final String command;
  final _options = <String, String>{};
  String? option(String name) => _options[name];
}
