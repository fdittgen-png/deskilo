// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1633, #4746 -- the MCP runtime checks of one target, judged from its evidence and the release it should run.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../mcp/mcp_endpoint.dart';
import 'mcp_readiness.dart';

import 'mcp_readiness_evidence.dart';

/// The routines whose contract lines readiness compares.
bool _isMcpContractRoutine(String line) => RegExp(
  r'^routine public\.(mcp_|operator_|identity_|decide_mcp|finalize_identity|database_admin)',
).hasMatch(line);

String _sha256Hex(String value) =>
    sha256.convert(utf8.encode(value)).toString();

/// A digest the Management API lists, or the digest of a raw value if an
/// API version answers the value itself (it is hashed here, never kept).
String _secretDigest(String listed) =>
    RegExp(r'^[0-9a-f]{64}$').hasMatch(listed) ? listed : _sha256Hex(listed);

const _area = ReadinessArea.mcpRuntime;
const _noDb = 'the database readiness read failed (schema before 0312?)';

ReadinessCheck _unknown(String code, String why) =>
    ReadinessCheck(_area, code, CheckOutcome.unknown, why);

ReadinessCheck _judge(
  String code,
  String failDetail, {
  required bool ok,
  String passDetail = '',
}) => ReadinessCheck(
  _area,
  code,
  ok ? CheckOutcome.pass : CheckOutcome.fail,
  ok ? passDetail : failDetail,
);

/// #1633 -- the MCP runtime area: the facade guard, the clients, the OAuth server, the catalogue the target serves, its
/// contract routines, its deployed functions and its endpoint, each judged from the evidence; what could not be
/// measured answers `unknown`.
List<ReadinessCheck> mcpRuntimeChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
  Map<String, Object?>? db,
  Map<String, Object?>? runtime,
) => [
  ..._guardChecks(db),
  ..._clientChecks(e, release, runtime),
  ..._authChecks(e),
  ..._catalogueChecks(e, release),
  ..._contractChecks(e, release),
  ..._deployChecks(e, release),
  ..._endpointChecks(e, release, db),
];

List<ReadinessCheck> _guardChecks(Map<String, Object?>? db) {
  final checks = <ReadinessCheck>[];
  final guard = db?['guard'];
  checks.add(
    guard is! Map
        ? _unknown('facade_guard', _noDb)
        : _judge(
            'facade_guard',
            'the delegated-token guard is incomplete: $guard',
            ok:
                guard['pre_request_installed'] == true &&
                (guard['tables_without_denial'] as List?)?.isEmpty == true,
          ),
  );
  return checks;
}

List<ReadinessCheck> _clientChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
  Map<String, Object?>? runtime,
) {
  final checks = <ReadinessCheck>[];
  if (runtime == null) {
    checks.add(_unknown('mcp_client_registered', _noDb));
  } else {
    final clients =
        (runtime['active_clients'] as List?)?.cast<Object?>() ?? const [];
    checks.add(
      _judge(
        'mcp_client_registered',
        'no assistant client is approved on this installation',
        ok: clients.isNotEmpty,
        passDetail: '${clients.length} approved',
      ),
    );
    final ids = e.oauthClientIds;
    checks
      ..add(
        ids == null
            ? _unknown(
                'oauth_clients_registered',
                'Auth\'s OAuth clients were not read (needs DESKILO_TARGET_AUTH_ADMIN_KEY)',
              )
            : _judge(
                'oauth_clients_registered',
                '${clients.where((c) => !ids.contains(c)).length} approved client(s) are not registered in Auth',
                ok: clients.isNotEmpty && clients.every(ids.contains),
              ),
      )
      ..add(
        _judge(
          'output_classified',
          'an implemented operation has no classified output',
          ok:
              (runtime['unclassified_operations'] as List?)?.isEmpty == true &&
              _localOutputClassified(release.catalogue),
        ),
      )
      ..add(
        _judge(
          'disclosure_ceiling',
          'the disclosure ceiling names a field the contract does not know',
          ok: (runtime['unknown_ceiling_fields'] as List?)?.isEmpty == true,
        ),
      );
    final limits = runtime['limits'];
    checks.add(
      _judge(
        'limits_bounded',
        'the MCP limits are missing or not positive',
        ok: limits is Map && limits.values.every((v) => v is int && v > 0),
        passDetail: '$limits',
      ),
    );
  }
  return checks;
}

List<ReadinessCheck> _authChecks(McpTargetEvidence e) {
  final checks = <ReadinessCheck>[];
  final auth = e.authConfig;
  checks.add(
    auth == null
        ? _unknown(
            'oauth_server_enabled',
            'the Auth configuration could not be read',
          )
        : !auth.containsKey('oauth_server_enabled')
        ? _unknown(
            'oauth_server_enabled',
            'this Auth version does not report an OAuth server capability',
          )
        : _judge(
            'oauth_server_enabled',
            'the OAuth 2.1 server is off in Auth',
            ok: auth['oauth_server_enabled'] == true,
          ),
  );
  return checks;
}

List<ReadinessCheck> _catalogueChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
) {
  final checks = <ReadinessCheck>[];
  final catalogue = e.catalogue;
  checks.add(
    catalogue == null
        ? _unknown(
            'catalogue_matches_release',
            'the operation catalogue could not be read',
          )
        : _judge(
            'catalogue_matches_release',
            'the target\'s operation catalogue is not this release\'s',
            ok: canonicalJson(catalogue) == canonicalJson(release.catalogue),
          ),
  );
  return checks;
}

List<ReadinessCheck> _contractChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
) {
  final checks = <ReadinessCheck>[];
  final lines = e.contractLines;
  if (lines == null) {
    checks.add(
      _unknown('contract_routines', 'the routine contract could not be read'),
    );
  } else {
    final expected = release.contractLines.where(_isMcpContractRoutine).toSet();
    final missing = expected.difference(lines).length;
    final extra = lines.difference(expected).length;
    checks.add(
      _judge(
        'contract_routines',
        '$missing routine line(s) differ from this release, $extra unexpected',
        ok: missing == 0 && extra == 0,
        passDetail: '${expected.length} routines match',
      ),
    );
  }
  return checks;
}

List<ReadinessCheck> _deployChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
) {
  final checks = <ReadinessCheck>[];
  final functions = e.deployedFunctions;
  if (functions == null) {
    checks.add(
      _unknown(
        'endpoint_deployed',
        'the deployed functions could not be listed',
      ),
    );
  } else {
    checks.add(
      _judge(
        'endpoint_deployed',
        '$mcpEndpointSlug is not deployed',
        ok: functions.contains(mcpEndpointSlug),
      ),
    );
    final unclassified = functions
        .where((f) => !release.classifiedFunctions.contains(f))
        .toList();
    checks.add(
      _judge(
        'edge_functions_classified',
        'deployed but not classified in supabase/functions/exposure.json: ${unclassified.join(', ')}',
        ok: unclassified.isEmpty,
      ),
    );
  }
  return checks;
}

List<ReadinessCheck> _endpointChecks(
  McpTargetEvidence e,
  McpReleaseExpectation release,
  Map<String, Object?>? db,
) {
  final checks = <ReadinessCheck>[];
  final status = e.anonymousEndpointStatus;
  checks
    ..add(switch (status) {
      null => _unknown(
        'endpoint_fails_closed',
        'the endpoint could not be reached',
      ),
      401 => const ReadinessCheck(
        _area,
        'endpoint_fails_closed',
        CheckOutcome.pass,
        'an anonymous call is refused (401)',
      ),
      503 => const ReadinessCheck(
        _area,
        'endpoint_fails_closed',
        CheckOutcome.fail,
        'endpoint_not_configured: it lacks DESKILO_INSTALLATION_ID or DESKILO_MCP_EPOCH (503)',
      ),
      _ => ReadinessCheck(
        _area,
        'endpoint_fails_closed',
        CheckOutcome.fail,
        'an anonymous call answered $status, not 401',
      ),
    })
    ..add(
      _secret(
        e,
        'endpoint_installation',
        'DESKILO_INSTALLATION_ID',
        db?['installation_id'] as String?,
        'installation_mismatch',
      ),
    )
    ..add(
      _secret(
        e,
        'endpoint_epoch',
        'DESKILO_MCP_EPOCH',
        db?['epoch'] == null ? null : '${db!['epoch']}',
        'epoch_mismatch',
      ),
    )
    ..add(_resource(e, release))
    ..add(
      db == null
          ? _unknown('runtime_state', _noDb)
          : ReadinessCheck(
              _area,
              'runtime_state',
              CheckOutcome.pass,
              db['enabled'] == true ? 'MCP is on' : 'MCP is off',
            ),
    );
  return checks;
}

bool _localOutputClassified(Map<String, Object?> catalogue) {
  final ops = catalogue['operations'];
  if (ops is! Map || ops.isEmpty) return false;
  return ops.values.every(
    (o) =>
        o is Map &&
        (o['dispatch'] != true ||
            (o['output'] is List && (o['output'] as List).isNotEmpty)),
  );
}

/// The endpoint's secret against the database's value, by digest only.
ReadinessCheck _secret(
  McpTargetEvidence e,
  String code,
  String name,
  String? expected,
  String mismatch,
) {
  const area = ReadinessArea.mcpRuntime;
  final digests = e.secretDigests;
  if (digests == null) {
    return ReadinessCheck(
      area,
      code,
      CheckOutcome.unknown,
      'the Edge secrets could not be listed',
    );
  }
  final listed = digests[name];
  if (listed == null || listed.isEmpty) {
    return ReadinessCheck(
      area,
      code,
      CheckOutcome.fail,
      '$name is not set: the endpoint serves nothing (503)',
    );
  }
  if (expected == null) {
    return ReadinessCheck(
      area,
      code,
      CheckOutcome.unknown,
      'the database value could not be read',
    );
  }
  return _secretDigest(listed) == _sha256Hex(expected)
      ? ReadinessCheck(
          area,
          code,
          CheckOutcome.pass,
          '$name matches the database',
        )
      : ReadinessCheck(
          area,
          code,
          CheckOutcome.fail,
          '$mismatch: $name is not this database\'s value; redeploy with the current one',
        );
}

ReadinessCheck _resource(McpTargetEvidence e, McpReleaseExpectation release) {
  const area = ReadinessArea.mcpRuntime;
  const code = 'resource_metadata';
  final meta = e.resourceMetadata;
  final issuer = e.authDiscovery?['issuer'];
  if (meta == null) {
    return const ReadinessCheck(
      area,
      code,
      CheckOutcome.unknown,
      'the protected-resource metadata could not be read',
    );
  }
  final expected =
      release.expectedResource?.toString() ??
      'https://${e.ref}.supabase.co/functions/v1/$mcpEndpointSlug';
  if (meta['resource'] != expected) {
    return ReadinessCheck(
      area,
      code,
      CheckOutcome.fail,
      'resource_mismatch: the endpoint names ${meta['resource']}, expected $expected',
    );
  }
  if (issuer is! String) {
    return const ReadinessCheck(
      area,
      code,
      CheckOutcome.unknown,
      'the Auth issuer was not discovered, so the authorization server cannot be compared',
    );
  }
  final servers = meta['authorization_servers'];
  return servers is List && servers.contains(issuer)
      ? const ReadinessCheck(area, code, CheckOutcome.pass)
      : ReadinessCheck(
          area,
          code,
          CheckOutcome.fail,
          'authorization_server_mismatch: the metadata names $servers, Auth answers as $issuer',
        );
}
