// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1626 — saving a workspace's MCP exposure. The workspace and the
// mutation id are fixed when the editor opens, so a retry replays the
// same save and a workspace switch can never retarget it; the expected
// revision is the one the owner looked at, so a concurrent change is a
// conflict to review, never an overwrite.
//
// #1625 — the draft also fixes the installation and account it was read
// from; the save goes there through that target's client. A retry of the
// unchanged draft keeps its id; a draft changed after a failed save is a
// new intent with a new id; a double tap joins the save in flight.
import 'package:meta/meta.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/mcp/mcp_operations.dart';
import '../../../core/mcp/mcp_spec.dart' show McpOperationSpec;
import '../domain/mcp_admin.dart';
import '../domain/mcp_context.dart';
import 'mcp_commands.dart';

/// #2391 — the process groups the policy screen shows, read from the
/// contract (`McpOperationSpec.group`): `own` first, then each group in
/// the order the catalogue first names it. An operation with a permission
/// the contract gives no group gets a group of its own, never `own`.
abstract final class McpOperationGroups {
  static const own = 'own';
  static const financial = 'financial';
  static const membership = 'membership';
  static const validations = 'validations';
  static const setup = 'setup';
  static const sessions = 'sessions';
}

@visibleForTesting
List<String> mcpOperationGroupsOf(Iterable<McpOperationSpec> specs) => {
  McpOperationGroups.own,
  for (final spec in specs)
    if (spec.dispatch) spec.group,
}.toList();

/// The groups of every catalogued operation, in screen order.
final List<String> mcpOperationGroups = mcpOperationGroupsOf(
  mcpOperations.values,
);

String mcpOperationGroup(String op) =>
    mcpOperations[op]?.group ?? McpOperationGroups.own;

/// What one save sends, frozen when it is sent.
class McpPolicyPayload {
  McpPolicyPayload({
    required this.enabled,
    required Iterable<String> operations,
    required this.targetCeiling,
    Iterable<String> optionalFields = const [],
  }) : operations = List.unmodifiable(operations.toList()..sort()),
       optionalFields = List.unmodifiable(optionalFields.toList()..sort());

  final bool enabled;
  final List<String> operations;
  final String targetCeiling;
  final List<String> optionalFields;

  String get _signature =>
      '$enabled|$targetCeiling|${operations.join(',')}|${optionalFields.join(',')}';

  @override
  bool operator ==(Object other) =>
      other is McpPolicyPayload && other._signature == _signature;

  @override
  int get hashCode => _signature.hashCode;
}

class McpPolicyDraft {
  McpPolicyDraft.from(McpPolicy base)
    : workspaceId = base.workspaceId,
      context = base.context,
      expectedRevision = base.revision,
      _mutationId = newRequestId(),
      enabled = base.enabled,
      operations = {...base.operations},
      targetCeiling = base.targetCeiling,
      optionalFields = base.optionalFields
          .where(base.availableOptionalFields.contains)
          .toSet();

  final String workspaceId;

  /// Where the base was read; null only for a policy read outside the
  /// registry, which cannot be saved.
  final McpContextRef? context;
  final int expectedRevision;
  String _mutationId;
  McpMutation<Object?>? _sent;
  bool enabled;
  final Set<String> operations;
  String targetCeiling;

  String get mutationId => _mutationId;

  /// #1809 — the optional fields offered, always within the maximum the
  /// policy was read with: a field the database no longer allows is
  /// dropped, never kept by a save.
  final Set<String> optionalFields;

  /// Operations this save would add: assistants already connected do not
  /// get them until each person consents again (0276).
  Set<String> added(McpPolicy base) => operations.difference(base.operations);

  /// The intent to send now: the last one again when nothing changed.
  McpMutation<Object?> intent() {
    final scope = context;
    if (scope == null) throw McpTargetUnverified(workspaceId);
    final payload = McpPolicyPayload(
      enabled: enabled && operations.isNotEmpty,
      operations: operations,
      targetCeiling: targetCeiling,
      optionalFields: optionalFields,
    );
    final sent = _sent;
    if (sent != null && sent.payload == payload) return sent;
    if (sent != null) _mutationId = newRequestId();
    return _sent = McpMutation<Object?>(
      scope: scope,
      operation: 'save_mcp_policy',
      payload: payload,
      mutationId: _mutationId,
    );
  }
}

class McpPolicyEditor {
  const McpPolicyEditor(this._commands);
  final McpCommands _commands;

  Future<PolicySaveResult> save(McpPolicyDraft draft) {
    final expected = draft.expectedRevision;
    return _commands.execute(draft.intent(), (repositories, m) {
      final p = m.payload! as McpPolicyPayload;
      final ctx = m.scope as McpContextRef;
      return repositories.admin.savePolicy(
        workspaceId: ctx.workspaceId,
        expectedRevision: expected,
        mutationId: m.mutationId,
        enabled: p.enabled,
        operations: p.operations.toSet(),
        targetCeiling: p.targetCeiling,
        optionalFields: p.optionalFields.toSet(),
      );
    });
  }
}
