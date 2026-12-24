// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before an entry is carried to another time, where the business asked for it (Settings, Calendar).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../l10n/context_l10n.dart';
import '../open_modal.dart';
import 'board_preferences.dart';
import 'board_words.dart';

/// Whether [change] goes ahead: at once where the business does not want the question, else as the person answers. [mine]
/// is an entry of the person who moves it; others are asked about because somebody else is told. [to] names the row it is
/// put into, where that is another one.
Future<bool> confirmBoardMove<T>(
  BuildContext context,
  WidgetRef ref,
  BoardChange<T> change, {
  required BoardZone zone,
  required bool mine,
  String? to,
}) async {
  final asked = switch (ref.read(boardPreferencesProvider).ask) {
    CalendarAsk.never => false,
    CalendarAsk.others => !mine,
    CalendarAsk.always => true,
  };
  final item = change.item, after = change.after;
  if (!asked || item == null || after == null) return true;
  final l10n = context.l10n, where = [?to, AppBoardWords.of(context).placement(after, zone)].join(', ');
  final agreed = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l10n.calendarAskMoveTitle),
      content: Text(mine ? l10n.labelWithValue(item.title, where) : l10n.calendarAskMoveText(item.title, where)),
      actions: [
        TextButton(
          key: const ValueKey('board-move-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('board-move-go'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.appointmentMove),
        ),
      ],
    ),
  );
  return agreed ?? false;
}
