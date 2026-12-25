// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question asked before a choice of the setup switches features off.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';

/// Asks whether features may be switched off: what they hold stays, but they stop working. Closing it is a no.
Future<bool> confirmSetupSwitchOff(BuildContext context) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('setup-levels-confirm-off'),
        content: Text(context.l10n.setupLevelsConfirmOff),
        actions: [
          TextButton(
            key: const ValueKey('setup-levels-confirm-off-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('setup-levels-confirm-off-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.setupLevelsApply),
          ),
        ],
      ),
    ) ??
    false;
