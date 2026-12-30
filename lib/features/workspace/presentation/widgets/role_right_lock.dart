// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Only what one holds can be handed on. The server says which rights the signed-in person may give; here a page asks what a
// switch may still do, and has one sentence for each case. Used by the roles page, its desk and the editor of one role.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_permission.dart';
import '../screens/roles_screen_labels.dart';

/// What the switch of one right may still do for the signed-in person.
enum RoleRightLock {
  /// On and off as they like.
  open,

  /// It is on and may be taken away, not put back.
  takeAwayOnly,

  /// It is off and stays off.
  locked;

  /// The case of [right], which the role holds or not ([held]); [mayGive] is what the server lets the person give, null while
  /// that is not read yet: nothing is locked then, and the server answers.
  static RoleRightLock of(WorkspacePermission right, {required bool held, required Set<WorkspacePermission>? mayGive}) {
    if (mayGive == null || mayGive.contains(right)) return open;
    return held ? takeAwayOnly : locked;
  }

  /// Why, in one sentence; null where nothing is locked.
  String? reason(AppLocalizations l10n) => switch (this) {
    open => null,
    takeAwayOnly => l10n.roleRightLockedOn,
    locked => l10n.roleRightLockedOff,
  };
}

/// The question asked before a right is taken away that the person cannot put back.
abstract final class RoleRightTakeAway {
  static const Key confirmKey = Key('role-right-take-away');
  static const Key cancelKey = Key('role-right-keep');

  /// Asks whether [right] is taken away although the person cannot put it back; false when they keep it.
  static Future<bool> confirm(BuildContext context, WorkspacePermission right) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (dialog) {
          final l10n = dialog.l10n;
          return AlertDialog(
            title: Text(l10n.roleRightTakeAwayTitle(permissionLabel(l10n, right))),
            content: Text(l10n.roleRightTakeAwayBody),
            actions: [
              TextButton(
                key: cancelKey,
                onPressed: () => Navigator.of(dialog).pop(false),
                child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
              ),
              FilledButton(
                key: confirmKey,
                onPressed: () => Navigator.of(dialog).pop(true),
                child: Text(l10n.roleRightTakeAway),
              ),
            ],
          );
        },
      ) ??
      false;
}
