// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setting that names a service is picked from the services of the business; nothing is typed.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/settings_commands.dart';
import '../../domain/setting_service.dart';
import '../settings_labels.dart';
import 'setting_about.dart';

/// What the setting holding [value] says: the service's name, that none is chosen, or that the one chosen is gone.
String serviceSettingText(AppLocalizations l10n, String value, List<SettingService> services) => value.trim().isEmpty
    ? l10n.settingServiceNone
    : serviceOfSetting(value, services)?.name ?? l10n.settingServiceGone;

/// Opens the picker of the setting of [about] over [services]; true when one was saved.
/// [about] names the setting and says, over the field, what it does and what it was before.
Future<bool> showSettingServiceSheet(
  BuildContext context,
  SettingsCommands commands, {
  required SettingAbout about,
  required List<SettingService> services,
  required String current,
}) {
  final l10n = context.l10n;
  final definition = about.definition;
  var picked = serviceOfSetting(current, services)?.id;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: settingLabel(l10n, definition.key),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('setting-service-save'),
      validate: () => {if (picked == null) 'service': l10n.settingServicePick},
      onSubmit: () async {
        try {
          await commands.save(workspaceId: about.workspaceId, definition: definition, text: picked!);
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.error('settings', 'save ${definition.key} failed', error: e, stackTrace: st);
          return l10n.settingCouldNotSave;
        }
      },
      builder: (context, refresh) => [
        about,
        Text(serviceSettingText(l10n, current, services), key: const ValueKey('setting-service-now')),
        const FormGap(),
        AppDropdownField<String?>(
          key: const ValueKey('setting-service'),
          fieldKey: 'service',
          label: l10n.settingServicePick,
          value: picked,
          items: [for (final s in services) (s.id, s.name)],
          onChanged: (v) {
            picked = v;
            refresh();
          },
        ),
      ],
    ),
  );
}
