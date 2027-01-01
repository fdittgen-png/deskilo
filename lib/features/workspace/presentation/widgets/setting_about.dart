// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands around one value in its task: what it does, its bounds, its floor, where it comes from, and the values it
// had before. The same words for who changes it and for who only reads it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/settings_providers.dart';
import '../screens/roles_screen_labels.dart';
import '../setting_value_text.dart';
import '../settings_labels.dart';

/// The words about [definition], whose values are in [set], and the way to its earlier values.
class SettingAbout extends ConsumerWidget {
  const SettingAbout({
    required this.definition,
    required this.set,
    required this.workspaceId,
    this.withheldBy,
    this.range = false,
    super.key,
  });

  final SettingDefinition definition;
  final SettingsSet set;

  /// The business the value belongs to; null for the installation's own.
  final String? workspaceId;

  /// The right that changes the value, where the reader does not hold it.
  final WorkspacePermission? withheldBy;

  /// Whether the bounds are said here: a field that is typed in says them itself.
  final bool range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = definition;
    final lines = [
      ?settingHint(l10n, d.key),
      if (range) ?settingRangeText(l10n, d, appFormatOf(context).money),
      if (d.floor != null) l10n.settingFloorNote('${d.floor}', settingUnitLabel(l10n, d.shownUnit, d.floor)),
      settingOriginLabel(l10n, set.originOf(d.key)),
      if (withheldBy != null) l10n.settingEditWithheld(permissionLabel(l10n, withheldBy!)),
      if (!d.editable) l10n.labelWithValue(l10n.settingGuardrail, d.note.isEmpty ? l10n.settingGuardrailFallback : d.note),
      if (set.holdsDefaultsOnly) l10n.settingsOfflineRegistry,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines) ...[Text(line), const FormGap()],
        TextButton.icon(
          key: ValueKey('setting-history-${d.key}'),
          icon: const Icon(Icons.history),
          label: Text(l10n.settingEarlierValues),
          onPressed: () => openHistory(context, ref, definition: d, workspaceId: workspaceId),
        ),
        const FormGap(),
      ],
    );
  }

  /// Lists the values [definition] of [workspaceId] has had, the newest first.
  @visibleForTesting
  static Future<void> openHistory(
    BuildContext context,
    WidgetRef ref, {
    required SettingDefinition definition,
    required String? workspaceId,
  }) async {
    final l10n = context.l10n;
    // a failed read of the history says so instead of doing nothing
    var versions = const <SettingVersion>[];
    final read = await runGuarded(
      context,
      domain: 'workspace',
      message: 'setting history read failed',
      errorText: l10n.readStateFailed,
      action: () async => versions = await ref.read(settingsSourceProvider).history(workspaceId, definition.key),
    );
    if (!read || !context.mounted) return;
    await showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (context) => SheetShell(
        title: '${l10n.settingEarlierValues} · ${settingLabel(l10n, definition.key)}',
        children: [
          if (versions.isEmpty) Text(l10n.settingHistoryEmpty),
          for (final v in versions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.settingVersionLine('${v.value}', settingUnitLabel(l10n, definition.shownUnit, switch (v.value) { final num n => n, _ => null }), v.validFrom)),
              subtitle: Text([
                if (v.validTo != null) l10n.settingVersionUntil(v.validTo!),
                if (v.note.isNotEmpty) v.note,
              ].join(' · ')),
            ),
        ],
      ),
    );
  }
}

/// The task of a value the reader may not change: [value] as it is now, and [about] with who may change it or why it
/// is fixed.
Future<void> showSettingToRead(BuildContext context, {required SettingAbout about, required String value}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (context) => SheetShell(
    key: ValueKey('setting-read-${about.definition.key}'),
    title: settingLabel(context.l10n, about.definition.key),
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      const FormGap(),
      about,
    ],
  ),
);
