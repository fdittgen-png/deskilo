// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One value met where changing single values is switched off: who may configure the business switches it on here and
// goes on to the value; anyone else reads who can.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../settings_labels.dart';

/// Says that single values are switched off, over the setting [definition]; true when the person, who
/// [mayConfigure], wants them switched on to change it.
Future<bool> showSettingSwitchedOff(
  BuildContext context, {
  required SettingDefinition definition,
  required bool mayConfigure,
}) async {
  final yes = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (context) {
      final l10n = context.l10n;
      final hint = settingHint(l10n, definition.key);
      return SheetShell(
        title: settingLabel(l10n, definition.key),
        children: [
          if (hint != null) ...[Text(hint), const FormGap()],
          Text(l10n.settingSwitchedOff, style: Theme.of(context).textTheme.titleSmall),
          const FormGap(),
          if (mayConfigure)
            FilledButton(
              key: const ValueKey('setting-switch-on'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.settingSwitchOnAndChange),
            )
          else
            Text(
              l10n.settingSwitchedOffWho(l10n.permManageConfiguration),
              key: const ValueKey('setting-switched-off-who'),
            ),
        ],
      );
    },
  );
  return yes ?? false;
}
