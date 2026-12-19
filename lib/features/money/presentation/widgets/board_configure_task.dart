// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- Configure, on the port a board is plugged into: its use, its place and what it shows are chosen as on its
// card in Devices (the same sheet, kept by the installation), without writing the board; then the task waits, each sign
// within its wait, until the same board says it is ready on its new use, and says so, or why it is not.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/board_ready_waits.dart';
import '../../../../core/devices/board_setup.dart';
import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/devices/device_board.dart';
import '../../../../core/devices/esp_rom/board_install.dart';
import '../../../../core/devices/esp_rom/board_settings.dart' show BoardRole;
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../providers/board_install_providers.dart';
import '../../providers/usb_link_providers.dart';
import '../screens/till_board_list.dart' show tillBoardFailureText;
import '../screens/till_board_purpose.dart';
import 'board_install_texts.dart';

/// The use a board shows for [purpose], as its settings name it.
BoardRole _boardRoleOf(TillBoardPurpose purpose) => switch (purpose) {
  TillBoardPurpose.till => BoardRole.till,
  TillBoardPurpose.priceTag => BoardRole.tag,
  TillBoardPurpose.seatDisplay => BoardRole.seat,
  TillBoardPurpose.kiosk => BoardRole.kiosk,
};

/// Where a configuration is: the step it waits on, or why it stopped.
class _Run extends ChangeNotifier {
  BoardInstallStep? step;
  Object? failure;
  bool busy = false;

  Future<void> wait(BoardInstaller installer, String path, String boardId, BoardRole role) async {
    busy = true;
    failure = null;
    step = null;
    notifyListeners();
    try {
      await installer.configure(
        path,
        (boardId: boardId, role: role.name, revision: null),
        BoardSetupEvents(
          step: (s) {
            step = s;
            notifyListeners();
          },
          confirmModel: (_, _) async => null,
        ),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.warn,
        'devices',
        'a board did not come up on its new use',
        error: e,
        stackTrace: st,
      );
      failure = e;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

/// Configure for the board on the port [path] of the business [workspaceId].
class BoardConfigureTask extends ConsumerStatefulWidget {
  const BoardConfigureTask({super.key, required this.path, required this.workspaceId});

  final String path;
  final String workspaceId;

  @override
  ConsumerState<BoardConfigureTask> createState() => _BoardConfigureTaskState();
}

class _BoardConfigureTaskState extends ConsumerState<BoardConfigureTask> {
  final _run = _Run();

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  Future<void> _choose(TillBoard board, BoardInstaller installer) async {
    TillBoardChoice? chosen;
    final saved = await showTillBoardPurposeSheet(
      context,
      board: board,
      save: (choice) async {
        await saveTillBoardChoice(ref.read(tillBoardPortProvider), board.id, choice);
        chosen = choice;
      },
    );
    ref.invalidate(connectedTillBoardsProvider(widget.workspaceId));
    if (!saved || chosen == null || !mounted) return;
    await _run.wait(installer, widget.path, board.deviceId, _boardRoleOf(chosen!.purpose));
  }

  /// The board known to the business: its use, the step waited on or why it stopped, and the button that changes it.
  Widget _board(BuildContext context, TillBoard board, BoardInstaller installer, ReadyWaits? waits) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: _run,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tillBoardPurposeLine(context, board) case final String line) Text(line),
          if (_run.step case final step? when _run.failure == null)
            Text(boardInstallStepText(l10n, step, 0, waits: waits), key: const ValueKey('board-configure-step')),
          if (_run.busy) ...[const FormGap.small(), const LinearProgressIndicator()],
          if (_run.failure case final failure?)
            Text(
              boardInstallFailureText(l10n, failure, waits: waits),
              key: const ValueKey('board-configure-failure'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              key: const ValueKey('board-configure-choose'),
              onPressed: _run.busy ? null : () => _choose(board, installer),
              child: Text(l10n.boardSetupConfigureChoose),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = ref.watch(usbLinkHostProvider).boards[widget.path]?.hello?.id;
    final installer = ref.watch(boardInstallerProvider);
    final read = ref.watch(connectedTillBoardsProvider(widget.workspaceId));
    final waits = ref.watch(readyWaitsProvider).value;
    return SheetShell(
      title: l10n.boardSetupConfigure,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.boardSetupConfigureIntro)),
            HelpDot(l10n.boardSetupConfigure, anchor: HelpAnchor.settingsDevicesInstall),
          ],
        ),
        const FormGap(),
        if (id == null || installer == null)
          Text(l10n.boardSetupConfigureNoBoard, key: const ValueKey('board-configure-no-board'))
        else
          AsyncReadBody<List<TillBoard>>.part(
            value: read,
            onRetry: () => ref.invalidate(connectedTillBoardsProvider(widget.workspaceId)),
            refusal: (e) => tillBoardFailureText(l10n, e),
            data: (boards) => switch (boards.where((b) => b.deviceId == id).firstOrNull) {
              null => Text(l10n.boardSetupConfigureUnknown, key: const ValueKey('board-configure-unknown')),
              final board => _board(context, board, installer, waits),
            },
          ),
      ],
    );
  }
}
