// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/assistant_setup_providers.dart';
import '../../providers/mcp_providers.dart';
import '../connect_assistant_screen.dart';

/// #1626/#1627/#1628 — the settings entries for assistants, in one
/// place so the settings screen grows by one line. Each shows only to
/// whom it can serve: a member of a workspace with `mcpAccess` on (their
/// own assistants), whoever the role matrix lets manage integrations (what it exposes), and this
/// database's administrators (approvals), whatever the workspace.
class McpSettingsTiles extends ConsumerWidget {
  const McpSettingsTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final on = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.mcpAccess);
    final manages = ref
        .watch(myPermissionsProvider)
        .contains(WorkspacePermission.manageIntegrations);
    final admin =
        ref
            .watch(myDatabaseCapabilitiesProvider)
            .value
            ?.databaseAdministrator ??
        false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (on)
          ListTile(
            key: const ValueKey('settings-assistants'),
            leading: const RowSign(Icons.smart_toy_outlined),
            title: Text(l10n.mcpAssistantsTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.assistants),
          ),
        // #2145 — the journey to a first call, for every member here.
        if (on)
          ListTile(
            key: const ValueKey('settings-connect-assistant'),
            leading: const RowSign(Icons.add_link),
            title: Text(l10n.mcpConnectTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(connectAssistantRoute),
          ),
        // #1827 — offered before mcpAccess is on: that is its second step.
        if (manages)
          ListTile(
            key: const ValueKey('settings-assistant-setup'),
            leading: const RowSign(Icons.checklist_outlined),
            title: Text(l10n.assistantSetupTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settingsAssistantSetup),
          ),
        if (on && manages)
          ListTile(
            key: const ValueKey('settings-assistant-policy'),
            leading: const RowSign(Icons.admin_panel_settings_outlined),
            title: Text(l10n.mcpPolicyTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settingsAssistants),
          ),
        // #1827 B — only the instance operator gets an answer here.
        const _InstanceConsoleTile(),
        if (admin)
          ListTile(
            key: const ValueKey('settings-assistant-review'),
            leading: const RowSign(Icons.how_to_reg_outlined),
            title: Text(l10n.mcpReviewTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.databaseAssistantApprovals),
          ),
      ],
    );
  }
}

/// #1827 B — shown only when the server answers the instance overview,
/// i.e. to the instance operator; asked once per visit.
class _InstanceConsoleTile extends ConsumerStatefulWidget {
  const _InstanceConsoleTile();

  @override
  ConsumerState<_InstanceConsoleTile> createState() =>
      _InstanceConsoleTileState();
}

class _InstanceConsoleTileState extends ConsumerState<_InstanceConsoleTile> {
  late final Future<bool> _operator = _isOperator();

  /// No answer — no backend, an older server, not the operator — is no
  /// tile, never an error on the account page.
  Future<bool> _isOperator() async {
    try {
      return await ref.read(assistantAccessProvider).instanceOverview() != null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('mcp', 'instance console not offered',
          error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<bool>(
      future: _operator,
      builder: (context, snap) => snap.data == true
          ? ListTile(
              key: const ValueKey('settings-instance-assistants'),
              leading: const RowSign(Icons.settings_input_antenna),
              title: Text(l10n.instanceTitle),
              // #2145 — unread installation notices (a waiting assistant,
              // a grant) on the tile that opens them.
              trailing: _NoticeBadge(
                count: ref.watch(myInstanceNoticesProvider).value?.unread ?? 0,
              ),
              onTap: () => context.push(Routes.installationAssistants),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _NoticeBadge extends StatelessWidget {
  const _NoticeBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Badge(
    key: ValueKey('settings-instance-notices-$count'),
    isLabelVisible: count > 0,
    label: Text('$count'),
    child: const Icon(Icons.chevron_right),
  );
}
