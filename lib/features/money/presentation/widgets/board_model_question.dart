// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- several board models are built on the same chip: before anything is written, the person says which one is
// plugged in, as printed on it. Closing the question is no answer, and nothing is written.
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
