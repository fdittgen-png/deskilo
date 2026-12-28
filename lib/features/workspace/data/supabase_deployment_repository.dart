// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/server_names.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/configuration_refusal.dart';
import '../domain/deployment.dart';

/// #988 — the deployment engine over the RPCs of migration 0186.
class SupabaseDeploymentRepository implements DeploymentRepository {
  SupabaseDeploymentRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<DeployableEntity>> entities() async {
    final result = await _client.rpc<dynamic>('deployable_entities');
    return [
      for (final e in result as List? ?? const [])
        DeployableEntity.fromJson(e as Map),
    ];
  }

  @override
  Future<DeploymentPreview> preview(
      String fromWorkspaceId, String toWorkspaceId, List<String> entities) async {
    final result = await _client.rpc<dynamic>('preview_deployment', params: {
      'p_from': fromWorkspaceId,
      'p_to': toWorkspaceId,
      'p_entities': entities,
    });
    return DeploymentPreview.fromJson(result as Map);
  }

  @override
  Future<DeploymentOutcome> deploy(
      String fromWorkspaceId, String toWorkspaceId, List<String> entities) async {
    final result = await _client.rpc<dynamic>('deploy_entities', params: {
      'p_from': fromWorkspaceId,
      'p_to': toWorkspaceId,
      'p_entities': entities,
    });
    final answer = result as Map;
    // #1004 — the plan's images and backgrounds: the rows already point
    // at the target's path; the bytes are copied here, one job each.
    // A copy that already exists is not a failure.
    for (final job in answer['copy_jobs'] as List? ?? const []) {
      final from = '${(job as Map)['from'] ?? ''}';
      final to = '${job['to'] ?? ''}';
      if (from.isEmpty || to.isEmpty) continue;
      try {
        await _client.storage.from(ServerBucket.floorPlans).copy(from, to);
      } on Object catch (e, st) {
        TraceLogger.instance.warn(
            'workspace', 'plan image copy $from -> $to failed',
            error: e, stackTrace: st);
      }
    }
    return (id: '${answer['id'] ?? ''}', refused: ConfigurationRefusal.listFrom(answer));
  }

  @override
  Future<void> rollback(String deploymentId) async {
    await _client.rpc<dynamic>('rollback_deployment', params: {
      'p_deployment_id': deploymentId,
    });
  }

  @override
  Future<List<Deployment>> journal(String pairId) async {
    final rows = await _client
        .from('deployments')
        .select()
        .eq('pair_id', pairId)
        .order('created_at', ascending: false)
        .limit(30);
    return [for (final r in rows) Deployment.fromRow(r)];
  }
}
