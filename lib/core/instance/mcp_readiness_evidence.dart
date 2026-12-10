// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1633, #4746 -- what the readiness evaluator reads: the facts measured on one target (null: could not be measured)
// and what the release expects of it. No field says "passed".

/// What the collector measured on ONE target. Built from the target's own
/// answers; there is deliberately no field a caller could set to "passed".
class McpTargetEvidence {
  const McpTargetEvidence({
    required this.ref,
    this.schemaMarker,
    this.database,
    this.authUrl,
    this.authConfig,
    this.authDiscovery,
    this.jwks,
    this.canonicalDiscovery,
    this.federationProvider,
    this.canonicalClient,
    this.oauthClientIds,
    this.secretDigests,
    this.deployedFunctions,
    this.anonymousEndpointStatus,
    this.resourceMetadata,
    this.catalogue,
    this.contractLines,
  });

  final String ref;

  /// `deskilo_schema_version` as the doctor's schema query read it.
  final int? schemaMarker;

  /// `operator_mcp_readiness()` (0312).
  final Map<String, Object?>? database;

  /// The exact Auth URL inspected — given by the operator or derived from
  /// the project and then CONFIRMED by [authDiscovery], never assumed.
  final Uri? authUrl;
  final Map<String, Object?>? authConfig;

  /// `<authUrl>/.well-known/openid-configuration`.
  final Map<String, Object?>? authDiscovery;
  final Map<String, Object?>? jwks;

  /// The canonical issuer's discovery document, for an `oidc` authority.
  final Map<String, Object?>? canonicalDiscovery;

  /// The target's `custom:deskilo` provider as Auth's admin API reads it back.
  final Map<String, Object?>? federationProvider;

  /// The canonical project's `identity_federation_clients` row naming this
  /// target, when the operator inspected the canonical project too.
  final Map<String, Object?>? canonicalClient;

  /// OAuth client ids registered in the target's Auth.
  final List<String>? oauthClientIds;

  /// Edge secret name → sha256 of its value. Values are never read.
  final Map<String, String>? secretDigests;
  final List<String>? deployedFunctions;

  /// What the endpoint answers an anonymous POST: 401 when configured,
  /// 503 when it lacks its installation or epoch.
  final int? anonymousEndpointStatus;
  final Map<String, Object?>? resourceMetadata;

  /// The target's `mcp_operation_catalogue()`.
  final Map<String, Object?>? catalogue;

  /// The target's contract lines for the MCP routines (same shape as
  /// assets/instance/contract.txt).
  final Set<String>? contractLines;
}

/// What THIS release expects of a target. Built from the repository.
class McpReleaseExpectation {
  const McpReleaseExpectation({
    required this.requiredSchemaVersion,
    required this.catalogue,
    required this.contractLines,
    required this.classifiedFunctions,
    this.expectedResource,
  });

  final int requiredSchemaVersion;
  final Map<String, Object?> catalogue;
  final Set<String> contractLines;
  final Set<String> classifiedFunctions;

  /// The canonical MCP resource; defaults to the project's function URL.
  final Uri? expectedResource;
}
