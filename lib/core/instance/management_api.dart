// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo/core/net/net_timeouts.dart';
import 'package:dio/dio.dart';

/// A Supabase organisation the token can create projects in.
typedef SupabaseOrganization = ({String id, String name});

/// A Supabase project as the Management API lists it.
typedef SupabaseProject = ({
  String ref,
  String name,
  String organizationId,
  String region,
  String status,
});

/// What the Management API answered that the wizard cannot proceed on:
/// the status and the message, for the screen and the trace.
class ManagementApiException implements Exception {
  const ManagementApiException(this.status, this.message);

  final int status;
  final String message;

  bool get unauthorized => status == 401 || status == 403;

  @override
  String toString() => 'ManagementApiException($status): $message';
}

/// The slice of the Supabase Management API the instance wizard needs
/// (#977). An interface so the wizard and the CLI can be driven by a
/// fake; [DioSupabaseManagement] is the real one.
abstract class SupabaseManagement {
  Future<List<SupabaseOrganization>> listOrganizations();
  Future<List<SupabaseProject>> listProjects();
  Future<SupabaseProject> createProject({
    required String organizationId,
    required String name,
    required String region,
    required String databasePassword,
  });
  Future<SupabaseProject> project(String ref);

  /// Runs [sql] against the project's database as the postgres role.
  Future<void> runSql(String ref, String sql);

  /// [sql]'s rows. `runSql` discards the answer; the doctor needs it.
  Future<List<Map<String, Object?>>> query(String ref, String sql);

  /// The project's live auth settings — the read beside [patchAuthConfig],
  /// so a check can compare what IS configured with what should be.
  Future<Map<String, Object?>> authConfig(String ref);

  /// #1308 — the slugs of the edge functions deployed on the project, so
  /// a wizard reopened on it resumes instead of redeploying everything.
  Future<List<String>> listFunctions(String ref);

  /// #3520 -- the deployed functions with the `verify_jwt` setting each one
  /// carries, for the drift check. `verifyJwt` is null when the API does not
  /// say, which a check must read as "not verified", never as a default.
  Future<List<({String slug, bool? verifyJwt})>> listDeployedFunctions(
    String ref,
  );

  /// Deploys one edge function from its sources.
  Future<void> deployFunction(
    String ref, {
    required String slug,
    required bool verifyJwt,
    required List<({String name, String content})> files,
  });

  /// The project's publishable key (`sb_publishable_…`), else the
  /// legacy anon key.
  Future<String> publishableKey(String ref);

  /// Patches the auth configuration (e-mail confirmation, allowed
  /// redirect URIs).
  Future<void> patchAuthConfig(String ref, Map<String, Object?> config);

  /// #3916 -- sets function settings (the project's Edge secrets) by name.
  /// The values are sent and never echoed: no message, trace or log of this
  /// call carries one, only the names.
  Future<void> setFunctionSecrets(String ref, Map<String, String> values);

  /// #3916 -- the names of the function settings with the digest the API lists
  /// for each. The value itself is never read.
  Future<Map<String, String>> listFunctionSecretDigests(String ref);
}

class DioSupabaseManagement implements SupabaseManagement {
  DioSupabaseManagement(String accessToken, {Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl,
              headers: {'Authorization': 'Bearer $accessToken'},
              connectTimeout: NetTimeouts.request,
              receiveTimeout: NetTimeouts.provisioning,
            ));

  static const baseUrl = 'https://api.supabase.com';

  final Dio _dio;

  Future<T> _call<T>(Future<Response<dynamic>> Function() request) async {
    try {
      final response = await request();
      return response.data as T;
    } on DioException catch (e, st) {
      // trace-exempt: rethrown as ManagementApiException, stack kept; the wizard traces.
      final data = e.response?.data;
      final message = switch (data) {
        final Map<dynamic, dynamic> m => '${m['message'] ?? m['error'] ?? data}',
        final String s when s.isNotEmpty => s,
        _ => e.message ?? 'network error',
      };
      Error.throwWithStackTrace(
          ManagementApiException(e.response?.statusCode ?? 0, message), st);
    }
  }

  SupabaseProject _project(Map<dynamic, dynamic> m) => (
        ref: '${m['id']}',
        name: '${m['name']}',
        organizationId: '${m['organization_id'] ?? ''}',
        region: '${m['region'] ?? ''}',
        status: '${m['status'] ?? ''}',
      );

  @override
  Future<List<SupabaseOrganization>> listOrganizations() async {
    final list = await _call<List<dynamic>>(() => _dio.get('/v1/organizations'));
    return [
      for (final o in list.cast<Map<dynamic, dynamic>>())
        (id: '${o['id']}', name: '${o['name']}'),
    ];
  }

  @override
  Future<List<SupabaseProject>> listProjects() async {
    final list = await _call<List<dynamic>>(() => _dio.get('/v1/projects'));
    return [for (final p in list.cast<Map<dynamic, dynamic>>()) _project(p)];
  }

  @override
  Future<SupabaseProject> createProject({
    required String organizationId,
    required String name,
    required String region,
    required String databasePassword,
  }) async {
    final m = await _call<Map<dynamic, dynamic>>(() => _dio.post(
          '/v1/projects',
          data: {
            'organization_id': organizationId,
            'name': name,
            'region': region,
            'db_pass': databasePassword,
          },
        ));
    return _project(m);
  }

  @override
  Future<SupabaseProject> project(String ref) async =>
      _project(await _call<Map<dynamic, dynamic>>(
          () => _dio.get('/v1/projects/$ref')));

  @override
  Future<void> runSql(String ref, String sql) => _call<dynamic>(() =>
      _dio.post('/v1/projects/$ref/database/query', data: {'query': sql}));

  @override
  Future<List<Map<String, Object?>>> query(String ref, String sql) async {
    final rows = await _call<List<dynamic>>(() => _dio
        .post('/v1/projects/$ref/database/query', data: {'query': sql}));
    return [
      for (final row in rows.cast<Map<dynamic, dynamic>>())
        {for (final e in row.entries) '${e.key}': e.value as Object?},
    ];
  }

  @override
  Future<Map<String, Object?>> authConfig(String ref) async {
    final config = await _call<Map<dynamic, dynamic>>(
        () => _dio.get('/v1/projects/$ref/config/auth'));
    return {for (final e in config.entries) '${e.key}': e.value as Object?};
  }

  @override
  Future<List<String>> listFunctions(String ref) async {
    final list = await _call<List<dynamic>>(
        () => _dio.get('/v1/projects/$ref/functions'));
    return [
      for (final f in list.cast<Map<dynamic, dynamic>>()) '${f['slug']}',
    ];
  }

  @override
  Future<List<({String slug, bool? verifyJwt})>> listDeployedFunctions(
    String ref,
  ) async {
    final list = await _call<List<Object?>>(
        () => _dio.get('/v1/projects/$ref/functions'));
    return [
      for (final f in list.cast<Map<Object?, Object?>>())
        (
          slug: '${f['slug']}',
          verifyJwt: f['verify_jwt'] is bool ? f['verify_jwt'] as bool : null,
        ),
    ];
  }

  @override
  Future<void> deployFunction(
    String ref, {
    required String slug,
    required bool verifyJwt,
    required List<({String name, String content})> files,
  }) =>
      _call<dynamic>(() => _dio.post(
            '/v1/projects/$ref/functions/deploy',
            queryParameters: {'slug': slug},
            data: FormData.fromMap({
              'metadata': jsonEncode({
                // #1137 — files are path-named (`<slug>/index.ts`,
                // `_shared/money.ts`) so a shared import resolves; the
                // entrypoint moves with them.
                'entrypoint_path': '$slug/index.ts',
                'name': slug,
                'verify_jwt': verifyJwt,
              }),
              'file': [
                for (final f in files)
                  MultipartFile.fromString(f.content, filename: f.name),
              ],
            }),
          ));

  @override
  Future<String> publishableKey(String ref) async {
    final list = await _call<List<dynamic>>(() => _dio.get(
        '/v1/projects/$ref/api-keys', queryParameters: {'reveal': 'true'}));
    final keys = list.cast<Map<dynamic, dynamic>>();
    for (final k in keys) {
      final key = '${k['api_key'] ?? ''}';
      if (key.startsWith('sb_publishable_')) return key;
    }
    for (final k in keys) {
      if ('${k['name']}' == 'anon') return '${k['api_key']}';
    }
    throw const ManagementApiException(404, 'no publishable key');
  }

  @override
  Future<void> patchAuthConfig(String ref, Map<String, Object?> config) =>
      _call<dynamic>(
          () => _dio.patch('/v1/projects/$ref/config/auth', data: config));

  @override
  Future<void> setFunctionSecrets(String ref, Map<String, String> values) =>
      _call<Object?>(() => _dio.post(
            '/v1/projects/$ref/secrets',
            data: [
              for (final e in values.entries) {'name': e.key, 'value': e.value},
            ],
          ));

  @override
  Future<Map<String, String>> listFunctionSecretDigests(String ref) async {
    final list = await _call<List<Object?>>(
        () => _dio.get('/v1/projects/$ref/secrets'));
    return {
      for (final s in list.cast<Map<Object?, Object?>>())
        '${s['name']}': '${s['value'] ?? ''}',
    };
  }
}
