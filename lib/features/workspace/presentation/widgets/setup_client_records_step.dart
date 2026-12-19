// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "client records": the values the business sets for its customers' client records, today the window
// after a practitioner's last appointment with a customer during which they still read the customer's record. Each
// value is a row of the settings registry, edited here by whoever holds its own right; the server decides again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/workspace.dart';
import '../../providers/workspace_providers.dart';
import 'settings_editor.dart';

/// The settings of the client records, whose keys share this prefix.
const _clientRecordSettingsPrefix = 'client_records.';

class SetupClientRecordsStep extends ConsumerWidget {
  const SetupClientRecordsStep({super.key, required this.workspace});

  final Workspace workspace;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
    key: const ValueKey('setup-client-records'),
    padding: AppSpacing.lgAll,
    children: [
      Text(context.l10n.setupStepHint('client_records')),
      const SizedBox(height: AppSpacing.md),
      SettingsEditor(
        scope: SettingScope.workspace,
        workspaceId: workspace.id,
        keyPrefix: _clientRecordSettingsPrefix,
        canEdit: true,
        held: ref.watch(myPermissionsProvider),
      ),
    ],
  );
}
