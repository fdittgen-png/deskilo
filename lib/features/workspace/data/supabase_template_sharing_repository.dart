// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/template_sharing.dart';

/// Shares configurations through the functions of the server, which hold every rule.
class SupabaseTemplateSharingRepository implements TemplateSharingRepository {
  const SupabaseTemplateSharingRepository(this.client);

  final SupabaseClient client;

  @override
  Future<List<NewerTemplateVersion>> newerVersions(String workspaceId) async {
    final rows = await client.rpc<Object?>('newer_workspace_templates_v1', params: {'p_workspace_id': workspaceId});
    return [
      for (final row in rows as List? ?? const [])
        if (row is Map) NewerTemplateVersion.fromJson(JsonReader.of(row, context: 'newer_templates')),
    ];
  }

  @override
  Future<TemplateAudiences> audiences(String templateId) async {
    final json = await client.rpc<Object?>('workspace_template_audiences_v1', params: {'p_template_id': templateId});
    return TemplateAudiences.fromJson(json! as Map);
  }

  @override
  Future<void> shareWithBusiness(String templateId, String workspaceId) => client.rpc<void>(
    'grant_workspace_template_business',
    params: {'p_template_id': templateId, 'p_workspace_id': workspaceId},
  );

  @override
  Future<void> shareWithOrganisation(String templateId, String organisationId) => client.rpc<void>(
    'grant_workspace_template_organisation',
    params: {'p_template_id': templateId, 'p_organisation_id': organisationId},
  );

  @override
  Future<void> withdraw(String templateId, String audienceId) => client.rpc<void>(
    'revoke_workspace_template_audience',
    params: {'p_template_id': templateId, 'p_audience_id': audienceId},
  );
}
