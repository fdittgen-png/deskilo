// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1633 — the evaluator: measured target facts in, named checks out. Every
// field of [McpTargetEvidence] is nullable, and null means "could not be
// measured"; a check that needs it answers `unknown`, which blocks.


import 'mcp_auth_checks.dart';
import 'mcp_readiness.dart';
import 'mcp_readiness_evidence.dart';
import 'mcp_readiness_runtime.dart';

export '../mcp/mcp_endpoint.dart' show mcpEndpointSlug;
export 'mcp_readiness_evidence.dart';

McpReadinessReport evaluateMcpReadiness(
  McpTargetEvidence e,
  McpReleaseExpectation release,
) {
  final db = e.database;
  Map<String, Object?>? areaOf(String name) => db?['areas'] is Map
      ? ((db!['areas'] as Map)[name] as Map?)?.cast<String, Object?>()
      : null;
  final federation = areaOf('canonical_federation');
  final eligibility = areaOf('database_eligibility');
  final exposure = areaOf('workspace_exposure');
  final consent = areaOf('user_consent');
  final runtime = areaOf('mcp_runtime');
  int? asInt(Object? v) => v is int ? v : int.tryParse('${v ?? ''}');

  final checks = <ReadinessCheck>[
    ...nativeAccessChecks(e, release.requiredSchemaVersion),
    ...federationChecks(e, federation),
    ..._eligibility(eligibility, asInt),
    _counted(
      ReadinessArea.workspaceExposure,
      'workspace_exposure_state',
      exposure,
      (m) =>
          '${m['workspaces_exposed']} of ${m['workspaces_with_policy']} workspace policies expose operations',
    ),
    _counted(
      ReadinessArea.userConsent,
      'user_consent_state',
      consent,
      (m) => '${m['active_connections']} active assistant connection(s)',
    ),
    ...mcpRuntimeChecks(e, release, db, runtime),
  ];
  return McpReadinessReport(
    McpTargetBinding(
      ref: e.ref,
      installationId: db?['installation_id'] as String?,
      epoch: asInt(db?['epoch']),
      schemaVersion: asInt(db?['schema_version']) ?? e.schemaMarker,
      fingerprint: db?['fingerprint'] as String?,
      enabled: db?['enabled'] as bool?,
    ),
    checks,
  );
}

/// A count the database answered is known; the number itself is not a gate.
ReadinessCheck _counted(
  ReadinessArea area,
  String code,
  Map<String, Object?>? facts,
  String Function(Map<String, Object?>) describe,
) => facts == null
    ? ReadinessCheck(
        area,
        code,
        CheckOutcome.unknown,
        'the database readiness read failed',
      )
    : ReadinessCheck(area, code, CheckOutcome.pass, describe(facts));

List<ReadinessCheck> _eligibility(
  Map<String, Object?>? m,
  int? Function(Object?) asInt,
) {
  const area = ReadinessArea.databaseEligibility;
  if (m == null) {
    return const [
      ReadinessCheck(
        area,
        'database_administrator',
        CheckOutcome.unknown,
        'the database readiness read failed',
      ),
    ];
  }
  final admins = asInt(m['administrators']) ?? 0;
  final unbound = asInt(m['administrators_without_identity']) ?? 0;
  return [
    if (admins > 0) ReadinessCheck(
            area,
            'database_administrator',
            CheckOutcome.pass,
            '$admins active',
          ) else const ReadinessCheck(
            area,
            'database_administrator',
            CheckOutcome.fail,
            'no database administrator. The infrastructure operator provisions one: '
                'dart run tool/instance.dart db-admins --ref <ref> grant --email <address> --apply',
          ),
    if (unbound == 0) const ReadinessCheck(area, 'administrators_bound', CheckOutcome.pass) else ReadinessCheck(
            area,
            'administrators_bound',
            CheckOutcome.fail,
            '$unbound administrator(s) without an active identity binding',
          ),
    ReadinessCheck(
      area,
      'eligibility_state',
      CheckOutcome.pass,
      '${m['eligible_users']} eligible, ${m['pending_requests']} pending',
    ),
  ];
}
