// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2484 -- THE editor of the settings registry: grouped by the registry's
// group key, one row per setting with its value, where it comes from, its
// bounds and unit, its security floor, and a history. A new setting adds a
// registry row and a label and appears here; there is no screen per setting.
// A guardrail (not editable) is shown with its reason and no edit button.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/setting_place.dart';
import '../../domain/setting_service.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/setting_places_provider.dart';
import '../../providers/setting_services_provider.dart';
import '../../providers/settings_providers.dart';
import '../screens/roles_screen_labels.dart';
import '../setting_value_text.dart';
import '../settings_labels.dart';
import 'setting_place_sheet.dart';
import 'setting_service_sheet.dart';
import 'setting_value_field.dart';

/// The settings of [scope] (and [group], when given). [workspaceId] is null
/// for the platform's own values; [canEdit] is whether the signed-in person
/// holds the permission (the server decides again).
@visibleForTesting
class SettingsEditor extends ConsumerWidget {
  const SettingsEditor({
    super.key,
    required this.scope,
    this.workspaceId,
    this.group,
    this.canEdit = false,
    this.keyPrefix,
    this.excludeKeyPrefix,
    this.held,
    this.hiddenKeys = const {},
  });

  final SettingScope scope;
  final String? workspaceId;
  final String? group;
  final bool canEdit;

  /// Only the settings whose key starts with it (the Stock settings page's `stock.`).
  final String? keyPrefix;

  /// Not the settings whose key starts with it: they are kept on a page of their
  /// own, and a note here says where (#4299).
  final String? excludeKeyPrefix;

  /// #5229 -- settings that do not apply here (the counter's settings of another country): not shown.
  final Set<String> hiddenKeys;

  /// #4655 -- the rights the person holds: when given, a setting is offered to edit only to who holds its own
  /// right (as the server asks), and one the person may not change says which right changes it.
  final Set<WorkspacePermission>? held;

  /// The right [d] names, or null when it names none this version knows (the server decides alone).
  static WorkspacePermission? _right(SettingDefinition d) =>
      WorkspacePermission.values.where((p) => p.wireName == d.editPermission).firstOrNull;

  /// The right that changes [d] when the person does not hold it; null when they do, or when nobody may.
  WorkspacePermission? _withheld(SettingDefinition d) => d.editable && !_holds(d) ? _right(d) : null;

  bool _holds(SettingDefinition d) {
    final right = _right(d);
    return held == null || right == null || held!.contains(right);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(settingsSetProvider(workspaceId));
    return async.when(
      loading: () => const LoadingView(),
      error: (e, st) => ReadFailureBanner(
        error: e,
        onRetry: () => ref.invalidate(settingsSetProvider(workspaceId)),
      ),
      data: (set) {
        final offline = set.holdsDefaultsOnly && set.definitions.isNotEmpty;
        final shown = [
          for (final d in set.definitions.values)
            if (d.allows(scope) &&
                (group == null || d.group == group) &&
                (keyPrefix == null || d.key.startsWith(keyPrefix!)) &&
                (excludeKeyPrefix == null || !d.key.startsWith(excludeKeyPrefix!)) &&
                !hiddenKeys.contains(d.key))
              d,
        ]..sort((a, b) {
            final byGroup = a.group.compareTo(b.group);
            return byGroup != 0 ? byGroup : a.key.compareTo(b.key);
          });
        final keptElsewhere = excludeKeyPrefix != null &&
            set.definitions.values.any((d) => d.allows(scope) && d.key.startsWith(excludeKeyPrefix!));
        if (shown.isEmpty && !keptElsewhere) return Text(l10n.settingsEmpty);
        String? lastGroup;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offline) Text(l10n.settingsOfflineRegistry),
            for (final d in shown) ...[
              if (d.group != lastGroup)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    settingGroupLabel(l10n, lastGroup = d.group),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              _SettingTile(
                definition: d,
                set: set,
                workspaceId: workspaceId,
                canEdit: canEdit && !offline && d.editable && _holds(d),
                withheldBy: _withheld(d),
              ),
            ],
            if (keptElsewhere) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.stockSettingsElsewhere, key: const ValueKey('settings-stock-elsewhere')),
              TextButton(
                key: const ValueKey('settings-stock-open'),
                onPressed: () {
                  Navigator.of(context).maybePop();
                  context.go(Routes.stockSettings);
                },
                child: Text(l10n.stockSettingsOpen),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SettingTile extends ConsumerWidget {
  const _SettingTile({
    required this.definition,
    required this.set,
    required this.workspaceId,
    required this.canEdit,
    this.withheldBy,
  });

  /// The right that changes this setting, when the person does not hold it.
  final WorkspacePermission? withheldBy;

  final SettingDefinition definition;
  final SettingsSet set;
  final String? workspaceId;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = definition;
    final unit = settingUnitLabel(l10n, d.unit);
    final value = set.effective[d.key] ?? d.defaultValue;
    // #5061 -- an amount kept in minor units is shown as money in the business's currency
    final money = appFormatOf(context).money;
    // #4495 -- a setting that names a place says which place, in words
    final places = d.key == settingKeyInvoiceSalePlace && workspaceId != null ? ref.watch(settingPlacesProvider(workspaceId!)).value : null;
    // and one that names a service says its name
    final services = d.key == settingKeyRoomHireService && workspaceId != null ? ref.watch(settingServicesProvider(workspaceId!)).value : null;
    final lines = [
      ?settingHint(l10n, d.key),
      ?settingRangeText(l10n, d, money),
      if (d.floor != null) l10n.settingFloorNote('${d.floor}', unit),
      settingOriginLabel(l10n, set.originOf(d.key)),
      if (withheldBy != null) l10n.settingEditWithheld(permissionLabel(l10n, withheldBy!)),
      if (!d.editable) l10n.labelWithValue(l10n.settingGuardrail, d.note.isEmpty ? l10n.settingGuardrailFallback : d.note),
    ];
    final theme = Theme.of(context);
    // The label and its text take the full width; the value and its buttons
    // sit on a line of their own, so a long label never shrinks to a sliver.
    return Padding(
      key: ValueKey('setting-${d.key}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!d.editable)
                const Padding(
                  padding: EdgeInsets.only(right: AppSpacing.sm),
                  child: Icon(Icons.lock_outline),
                ),
              Expanded(
                child: Text(
                  settingLabel(l10n, d.key),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty)
            Text(lines.join('\n'), style: theme.textTheme.bodySmall),
          Row(
            children: [
              Expanded(
                child: Text(switch ((places, services)) {
                  (final places?, _) => placeSettingText(l10n, '$value', places),
                  (_, final services?) => serviceSettingText(l10n, '$value', services),
                  _ => settingNowText(l10n, d, value, _valueText(context, value), money),
                }),
              ),
              IconButton(
                key: ValueKey('setting-history-${d.key}'),
                // #5229 -- the button names its setting: a reader hears which history it opens
                tooltip: l10n.settingHistoryOf(settingLabel(l10n, d.key)),
                icon: const Icon(Icons.history),
                onPressed: () => _showHistory(context, ref),
              ),
              if (canEdit)
                IconButton(
                  key: ValueKey('setting-edit-${d.key}'),
                  tooltip: l10n.settingEditOf(settingLabel(l10n, d.key)),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(context, ref, value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showHistory(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    // #4649 -- a failed read of the history says so instead of doing nothing
    var versions = const <SettingVersion>[];
    final read = await runGuarded(
      context,
      domain: 'workspace',
      message: 'setting history read failed',
      errorText: l10n.readStateFailed,
      action: () async => versions = await ref.read(settingsSourceProvider).history(workspaceId, definition.key),
    );
    if (!read || !context.mounted) return;
    final unit = settingUnitLabel(l10n, definition.unit);
    // #4660 -- a task: a side panel at the desk beside the rules, a sheet on a phone
    await showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (context) => SheetShell(
        title: '${l10n.settingHistory} · ${settingLabel(l10n, definition.key)}',
        children: [
          if (versions.isEmpty) Text(l10n.settingHistoryEmpty),
          for (final v in versions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.settingVersionLine('${v.value}', unit, v.validFrom)),
              subtitle: Text([
                if (v.validTo != null) l10n.settingVersionUntil(v.validTo!),
                if (v.note.isNotEmpty) v.note,
              ].join(' · ')),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Object current) async {
    final l10n = context.l10n;
    final commands = ref.read(settingsCommandsProvider);
    final fields = FormControllers({'value': '$current', 'note': ''});
    final d = definition;
    if (d.key == settingKeyInvoiceSalePlace && workspaceId != null) {
      final places = await ref.read(settingPlacesProvider(workspaceId!).future);
      if (!context.mounted) return;
      final picked = await showSettingPlaceSheet(context, commands, definition: d, workspaceId: workspaceId!, places: places, current: '$current');
      if (picked) ref..invalidate(settingsSetProvider(workspaceId))..invalidate(currentSettingsProvider);
      return;
    }
    if (d.key == settingKeyRoomHireService && workspaceId != null) {
      final services = await ref.read(settingServicesProvider(workspaceId!).future);
      if (!context.mounted) return;
      final picked = await showSettingServiceSheet(context, commands, definition: d, workspaceId: workspaceId!, services: services, current: '$current');
      if (picked) ref..invalidate(settingsSetProvider(workspaceId))..invalidate(currentSettingsProvider);
      return;
    }
    final saved = await showAppFormSheet(
      context,
      AppFormSheet(
        title: settingLabel(l10n, d.key),
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('setting-save'),
        onDispose: fields.dispose,
        validate: () {
          final problem = commands.problemOf(d, fields.text('value'));
          return {if (problem != null) 'value': settingProblemLabel(l10n, problem)};
        },
        onSubmit: () async {
          try {
            await commands.save(
              workspaceId: workspaceId,
              definition: d,
              text: fields.text('value'),
              note: fields.text('note'),
            );
            return null;
          } on Object catch (e, st) {
            TraceLogger.instance.error('settings', 'save ${d.key} failed',
                error: e, stackTrace: st);
            return l10n.settingCouldNotSave;
          }
        },
        builder: (context, refresh) => [
          settingValueField(l10n, d, fields, refresh, money: appFormatOf(context).money),
          const FormGap(),
          AppTextField(
            key: const ValueKey('setting-note'),
            controller: fields['note'],
            label: l10n.settingNoteField,
          ),
        ],
      ),
    );
    if (saved) {
      ref
        ..invalidate(settingsSetProvider(workspaceId))
        ..invalidate(currentSettingsProvider);
    }
  }
}

/// Opens the editor of [scope] in a full-height sheet: the two entry points
/// (the workspace settings and the platform-owner list) share it.
Future<void> showSettingsEditorSheet(
  BuildContext context, {
  required String title,
  required SettingScope scope,
  String? workspaceId,
  required bool canEdit,
}) =>
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (context) => SheetShell(
        title: title,
        children: [
          SettingsEditor(
            scope: scope,
            workspaceId: workspaceId,
            canEdit: canEdit,
            // #4299 — the stock settings are kept on the Stock settings page only
            excludeKeyPrefix: scope == SettingScope.workspace ? 'stock.' : null,
          ),
        ],
      ),
    );

/// #4652 -- a rule's value in words: yes or no, a number as the reader writes it, anything else as it is stored.
String _valueText(BuildContext context, Object? value) => switch (value) {
  true => context.l10n.compareYes,
  false => context.l10n.compareNo,
  final num n => appFormatOf(context).number(n),
  _ => '$value',
};
