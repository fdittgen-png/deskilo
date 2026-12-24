// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that changes ONE setting: opened from its row on the settings page, and from a page that needs just this
// value (the amount one person may decide), which it returns to.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/setting_place.dart';
import '../../domain/setting_service.dart';
import '../../providers/setting_places_provider.dart';
import '../../providers/setting_services_provider.dart';
import '../../providers/settings_providers.dart';
import '../settings_labels.dart';
import 'setting_place_sheet.dart';
import 'setting_service_sheet.dart';
import 'setting_value_field.dart';

/// The sheet of one setting. Another feature opens it through settingEditOpenerProvider.
abstract final class SettingEditSheet {
  /// The two fields: the value (the name settingValueField reads it by) and why it changes.
  static const _value = 'value';
  static const _note = 'note';

  /// Edits [definition] of [workspaceId] (null: the platform's own value), holding [current] now; true once it is saved.
  /// [hint] is said above the field where the page around does not already say what the setting does.
  static Future<bool> open(
    BuildContext context,
    WidgetRef ref, {
    required SettingDefinition definition,
    required String? workspaceId,
    required Object current,
    String? hint,
  }) async {
    final l10n = context.l10n;
    final commands = ref.read(settingsCommandsProvider);
    final fields = FormControllers({_value: '$current', _note: ''});
    final d = definition;
    final saved = await showAppFormSheet(
      context,
      AppFormSheet(
        title: settingLabel(l10n, d.key),
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('setting-save'),
        onDispose: fields.dispose,
        validate: () {
          final problem = commands.problemOf(d, fields.text(_value));
          return {if (problem != null) _value: settingProblemLabel(l10n, problem)};
        },
        onSubmit: () async {
          try {
            await commands.save(
              workspaceId: workspaceId,
              definition: d,
              text: fields.text(_value),
              note: fields.text(_note),
            );
            return null;
          } on Object catch (e, st) {
            TraceLogger.instance.error('settings', 'save ${d.key} failed', error: e, stackTrace: st);
            return l10n.settingCouldNotSave;
          }
        },
        builder: (context, refresh) => [
          if (hint != null) ...[Text(hint), const FormGap()],
          settingValueField(l10n, d, fields, refresh, money: appFormatOf(context).money),
          // only fills the field: Save stays the step that writes
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('setting-standard'),
              onPressed: () {
                fields[_value].text = '${d.defaultValue}';
                refresh();
              },
              child: Text(l10n.settingUseStandard),
            ),
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('setting-note'),
            controller: fields[_note],
            label: l10n.settingNoteField,
          ),
        ],
      ),
    );
    if (saved && context.mounted) {
      ref
        ..invalidate(settingsSetProvider(workspaceId))
        ..invalidate(currentSettingsProvider);
    }
    return saved;
  }

  /// Edits [definition] of [workspaceId] with the control it needs: the place invoices are made from and the service of
  /// a room hire are picked from a list, any other value has the sheet of [open]. True once it is saved.
  static Future<bool> openFor(
    BuildContext context,
    WidgetRef ref, {
    required SettingDefinition definition,
    required String? workspaceId,
    required Object current,
    String? hint,
  }) async {
    final d = definition;
    final commands = ref.read(settingsCommandsProvider);
    final bool picked;
    if (d.key == settingKeyInvoiceSalePlace && workspaceId != null) {
      final places = await ref.read(settingPlacesProvider(workspaceId).future);
      if (!context.mounted) return false;
      picked = await showSettingPlaceSheet(context, commands, definition: d, workspaceId: workspaceId, places: places, current: '$current');
    } else if (d.key == settingKeyRoomHireService && workspaceId != null) {
      final services = await ref.read(settingServicesProvider(workspaceId).future);
      if (!context.mounted) return false;
      picked = await showSettingServiceSheet(context, commands, definition: d, workspaceId: workspaceId, services: services, current: '$current');
    } else {
      return open(context, ref, definition: d, workspaceId: workspaceId, current: current, hint: hint);
    }
    if (picked) {
      ref
        ..invalidate(settingsSetProvider(workspaceId))
        ..invalidate(currentSettingsProvider);
    }
    return picked;
  }

  /// The same for the setting named [key] of [workspaceId] (null: the platform's own value), read first; false when it
  /// could not be read, which is said, or was not saved.
  static Future<bool> openKey(
    BuildContext context,
    WidgetRef ref, {
    required String? workspaceId,
    required String key,
  }) async {
    final l10n = context.l10n;
    SettingsSet? held;
    final read = await runGuarded(
      context,
      domain: 'settings',
      message: 'the setting $key was not read',
      errorText: l10n.readStateFailed,
      action: () async => held = await ref.read(settingsSourceProvider).load(workspaceId),
    );
    final definition = held?.definitions[key];
    final current = held?.effective[key];
    if (!read || !context.mounted || definition == null || current == null) return false;
    return openFor(
      context,
      ref,
      definition: definition,
      workspaceId: workspaceId,
      current: current,
      hint: settingHint(l10n, key),
    );
  }
}
