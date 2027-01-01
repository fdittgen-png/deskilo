// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- several board models are built on the same chip: before anything is written, the person says which one is
// plugged in, as printed on it. Closing the question is no answer, and nothing is written.
// #5257 -- the other question before a write: an install that lays the board's memory out anew removes its identity, or
// what the app cannot read; closing it keeps the board as it is.
import 'package:flutter/material.dart';

import '../../../../core/devices/device_code.dart' show BoardProfile;
import '../../../../core/devices/esp_rom/esp_chip_info.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import 'board_install_texts.dart';

/// Asks which of [models] the board with [chip] is; [named] (the model chosen in the form) is shown first. Null when the
/// person does not say.
Future<BoardProfile?> askBoardModel(
  BuildContext context,
  List<BoardProfile> models,
  EspChipInfo chip, {
  BoardProfile? named,
}) {
  final l10n = context.l10n;
  final ordered = [?named, ...models.where((m) => m != named)];
  return showAppDialog<BoardProfile>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('board-model-question'),
      title: Text(l10n.boardSetupModelTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.boardSetupModelBody(espChipName(chip.chip) ?? chip.chip.name)),
            for (final m in ordered)
              ListTile(
                key: ValueKey('board-model-question-${m.name}'),
                title: Text(m.model),
                onTap: () => Navigator.of(context).pop(m),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('board-model-question-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    ),
  );
}

/// #5257 -- asks whether an install may remove what the board holds: its identity, or ([unknown]) what the app cannot
/// read. True only for a yes.
Future<bool> askBoardErase(BuildContext context, {required bool unknown}) async {
  final l10n = context.l10n;
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('board-erase-question'),
      title: Text(l10n.boardSetupEraseTitle),
      content: SingleChildScrollView(
        child: Text(unknown ? l10n.boardSetupEraseUnknown : l10n.boardSetupEraseIdentity),
      ),
      actions: [
        TextButton(
          key: const ValueKey('board-erase-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('board-erase-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.boardSetupEraseConfirm),
        ),
      ],
    ),
  );
  return yes ?? false;
}
