// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A short list of the settings registry on a page about something else (the till, the stock, the client records): one
// row per value, in the order of their names. A new setting adds a registry row and a label and appears here. The page
// of all values, with its sections and its filter, is SettingsValuesScreen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/settings_providers.dart';
import '../setting_sections.dart';
import 'setting_row.dart';

/// The settings of [scope] whose key starts with [keyPrefix], when given. [workspaceId] is null for the platform's own
/// values; [canEdit] is whether the signed-in person holds the permission (the server decides again).
@visibleForTesting
class SettingsEditor extends ConsumerWidget {
  const SettingsEditor({
    super.key,
    required this.scope,
    this.workspaceId,
    this.canEdit = false,
    this.keyPrefix,
    this.held,
    this.hiddenKeys = const {},
  });

  final SettingScope scope;
  final String? workspaceId;
  final bool canEdit;

  /// Only the settings whose key starts with it (the Stock settings page's `stock.`).
  final String? keyPrefix;

  /// Settings that do not apply here (the counter's settings of another country): not shown.
  final Set<String> hiddenKeys;

  /// The rights the person holds: when given, a setting is offered to edit only to who holds its own right (as the
  /// server asks), and the task of one the person may not change says which right changes it.
  final Set<WorkspacePermission>? held;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ref.watch(settingsSetProvider(workspaceId)).when(
      loading: () => const LoadingView(),
      error: (e, st) => ReadFailureBanner(
        error: e,
        onRetry: () => ref.invalidate(settingsSetProvider(workspaceId)),
      ),
      data: (set) {
        final shown = settingsByName(
          l10n,
          set.definitions.values.where(
            (d) => d.allows(scope) && d.key.startsWith(keyPrefix ?? '') && !hiddenKeys.contains(d.key),
          ),
        );
        if (shown.isEmpty) return Text(l10n.settingsEmpty);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (set.holdsDefaultsOnly) Text(l10n.settingsOfflineRegistry),
            for (final d in shown)
              SettingRow(definition: d, set: set, workspaceId: workspaceId, canEdit: canEdit, held: held),
          ],
        );
      },
    );
  }
}
