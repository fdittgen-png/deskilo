// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Credit notes that are switched off, met where one is wanted: whoever may
// switch features on does it here and goes on; anyone else is told who can.
// Wired into the invoice's page by feature_sheets_wiring.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../core/ui/open_modal.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/feature_switch_flow.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Asks whether to switch credit notes on and does it, with what they need:
/// true once they are on. Someone who may not is told who can. There is one
/// question: where other functions come on as well, the switch asks it itself
/// and names them.
Future<bool> switchCreditNotesOn(BuildContext context, WidgetRef ref) async {
  final allowed = ref
      .read(myPermissionsProvider)
      .contains(WorkspacePermission.workspaceSettings);
  final workspace = ref.read(currentWorkspaceProvider).value;
  final bringsOthers = workspace != null &&
      alsoEnabledWith(
        raw: resolveEnabledFeatures(workspace.featureFlags),
        feature: WorkspaceFeature.invoiceCreditNotes,
      ).isNotEmpty;
  if (!allowed || !bringsOthers) {
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (context) => _SwitchOnDialog(allowed: allowed),
    );
    if (yes != true || !context.mounted) return false;
  }
  if (workspace == null) return false;
  await switchWorkspaceFeature(
    context,
    ref,
    workspace: workspace,
    feature: WorkspaceFeature.invoiceCreditNotes,
    value: true,
  );
  if (!context.mounted) return false;
  // What the business has stored now decides, not what was asked for: the
  // switch says itself when it was refused.
  final now = await ref.read(currentWorkspaceProvider.future);
  return now != null &&
      resolveEnabledFeatures(now.featureFlags).contains(WorkspaceFeature.invoiceCreditNotes);
}

/// The question to someone who is [allowed] to switch features, or the word
/// who can.
class _SwitchOnDialog extends StatelessWidget {
  const _SwitchOnDialog({required this.allowed});

  final bool allowed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final words = MaterialLocalizations.of(context);
    return AlertDialog(
      key: const ValueKey('credit-notes-off-dialog'),
      title: Text(l.creditOffTitle),
      content: Text(
        allowed ? l.creditOffAsk : l.creditOffWho(l.permWorkspaceSettings),
      ),
      actions: [
        TextButton(
          key: const ValueKey('credit-notes-off-close'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(allowed ? words.cancelButtonLabel : words.closeButtonLabel),
        ),
        if (allowed)
          FilledButton(
            key: const ValueKey('credit-notes-off-switch'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.creditOffSwitch),
          ),
      ],
    );
  }
}
