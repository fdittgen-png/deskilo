// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- Settings › Devices on a computer that can host a board on its cable: the ports a board may be on, and for each
// one connected, what it says of itself. A board without Wi-Fi reaches the business this way while the app stays open.
// A phone or tablet with USB host (Android) shows it too, and asks the person for each port first: a port refused says
// so on its row. A board that answers without the link is named one whose firmware is to be updated.
// Nothing shows where the platform has no serial port (the web, iOS).
// #4466 -- a port with no board connected through it offers to install a board on it (BoardInstallTask).
// #5125 -- each port says what it is (the board's flash bridge, its own USB, or of unknown kind) where the computer can
// tell, and why it could not be opened (another program holds it, the computer refuses it, it is gone); a known board
// plugged in without its driver is named. A board this device hosts that went away is shown while it is looked for
// again, and once the search ended; Forget stops it.
// #5127 -- each port offers Install, Update and Repair; a port whose board said who it is offers Configure (for the
// business's owner) instead of Install. Forget also gives up a write of that board that never finished, with its backup.
// #5257 -- a board written from here that has not shown yet that it works keeps what it held before: its port says so and
// offers Restore, and "The board works", which ends it. The server ends it too, once it hears the board with the
// firmware written.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/board_usb_ids.dart';
import '../../../../core/devices/esp_rom/board_install_journal.dart';
import '../../../../core/devices/usb_link_host.dart';
import '../../../../core/devices/usb_port_info.dart';
import '../../../../core/devices/usb_serial_refusal.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/board_install_providers.dart';
import '../../providers/usb_link_providers.dart';
import 'board_configure_task.dart';
import 'board_install_task.dart';
import 'pairing_waits_sheet.dart';

class UsbBoardsPanel extends ConsumerWidget {
  const UsbBoardsPanel({super.key, this.workspaceId});

  /// #5127 -- the business a board is configured for; null when the person is not its owner.
  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(usbLinkHostProvider);
    if (!host.available) return const SizedBox.shrink();
    final installer = ref.watch(boardInstallerProvider);
    ref.watch(boardProofProvider);
    final kept = ref.watch(keptBoardsProvider).value ?? const [];
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) => _Panel(
        host: host,
        installable: installer != null,
        workspaceId: workspaceId,
        kept: kept,
        changed: () => ref.invalidate(keptBoardsProvider),
        works: (board) async {
          await installer?.works(board);
          if (ref.context.mounted) ref.invalidate(keptBoardsProvider);
        },
        forget: (id) async {
          host.forget(id);
          await installer?.forgetBoard(id);
          if (ref.context.mounted) ref.invalidate(keptBoardsProvider);
        },
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.host,
    required this.installable,
    required this.workspaceId,
    required this.kept,
    required this.changed,
    required this.works,
    required this.forget,
  });

  final UsbLinkHost host;
  final String? workspaceId;

  /// #5127 -- stops looking for a board, and gives up a write of it that never finished.
  final Future<void> Function(String id) forget;

  /// #5257 -- the boards that have not shown yet that they work, each with its backup; what ends one; and that a task
  /// may have changed them.
  final List<BoardInstallRecord> kept;
  final Future<void> Function(BoardInstallRecord board) works;
  final VoidCallback changed;

  /// The one on [path]: named by its board's hello, else the last written there.
  BoardInstallRecord? _keptOn(String path, String? boardId) =>
      kept.where((k) => boardId != null && k.boardId == boardId).firstOrNull ?? // empty-ok: no such board is kept
      kept.where((k) => k.port == path && (boardId == null || k.boardId == null)).firstOrNull;

  /// #4466 -- whether a board may be installed on a free port from here.
  final bool installable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ports = {...host.ports(), ...host.boards.keys}.toList()..sort();
    final kinds = {for (final i in host.describe()) i.path: i};
    final driverless = [for (final i in kinds.values) if (i.path == null && i.boards.isNotEmpty) i.boards.first.profile.model];
    return Card(
      key: const ValueKey('devices-usb'),
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.devicesUsbTitle, style: theme.textTheme.titleMedium),
            Text(l10n.devicesUsbHint, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            if (ports.isEmpty && host.sought.isEmpty && driverless.isEmpty)
              Text(
                l10n.devicesUsbNone,
                key: const ValueKey('devices-usb-none'),
              ),
            for (final path in ports) _row(context, path, host.boards[path], kinds[path]),
            for (final (i, model) in driverless.indexed)
              Text(l10n.devicesUsbDriverMissing(model), key: ValueKey('devices-usb-driver-$i')),
            for (final MapEntry(key: id, value: s) in host.sought.entries) _sought(context, id, s),
            // #5124 -- how long this device waits while it connects a board on its cable
            const Align(alignment: AlignmentDirectional.centerEnd, child: PairingWaitsButton()),
          ],
        ),
      ),
    );
  }

  Widget _sought(BuildContext context, String id, UsbLinkSought s) {
    final l10n = context.l10n;
    return Padding(
      key: ValueKey('devices-usb-sought-$id'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.gaveUp ? l10n.devicesUsbSoughtGaveUp(id) : l10n.devicesUsbSought(id, s.tries)),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: ValueKey('devices-usb-forget-$id'),
              onPressed: () => unawaited(forget(id)),
              child: Text(l10n.devicesUsbForget),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String path, UsbLinkBoard? board, UsbPortInfo? kind) {
    final l10n = context.l10n;
    final hello = board?.hello;
    final said = hello != null
        ? l10n.devicesUsbBoard(hello.id, hello.firmware ?? '—')
        : board?.searching ?? false
        ? l10n.devicesUsbSearching
        : board?.outdated ?? false
        ? l10n.devicesUsbOutdated
        : l10n.devicesUsbWaiting;
    final problem = host.problems[path];
    final before = installable ? _keptOn(path, hello?.id) : null;
    // a column, not a tile with a trailing button: the button keeps its words on a phone's width
    return Padding(
      key: ValueKey('devices-usb-$path'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(path, style: Theme.of(context).textTheme.bodyLarge),
          if (kind != null)
            Text(
              _role(l10n, kind.role),
              key: ValueKey('devices-usb-role-$path'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (board != null)
            Text(said, key: ValueKey('devices-usb-said-$path'))
          else if (host.refused.contains(path))
            Text(l10n.devicesUsbRefused, key: ValueKey('devices-usb-refused-$path'))
          else if (problem != null)
            Text(_problem(l10n, problem), key: ValueKey('devices-usb-problem-$path')),
          if (before != null)
            Text(
              l10n.boardSetupBackupKept(before.version, switch (before.backupAt) {
                final at? => businessClockFormatOf(context).datesAndTime(DateShape.date, at),
                null => '—',
              }),
              key: ValueKey('devices-usb-kept-$path'),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (before != null) ...[
                  FilledButton.tonal(
                    key: ValueKey('devices-usb-works-$path'),
                    onPressed: () => unawaited(works(before)),
                    child: Text(l10n.boardSetupBoardWorks),
                  ),
                  TextButton(
                    key: ValueKey('devices-usb-restore-$path'),
                    onPressed: () => _write(context, path, BoardAction.restore, kept: before),
                    child: Text(l10n.boardSetupRestore),
                  ),
                ],
                if (installable) ...[
                  if (hello == null)
                    TextButton(
                      key: ValueKey('devices-usb-install-$path'),
                      onPressed: () => _write(context, path, BoardAction.install),
                      child: Text(l10n.boardInstallOpen),
                    )
                  else if (workspaceId case final workspace?)
                    TextButton(
                      key: ValueKey('devices-usb-configure-$path'),
                      onPressed: () => _configure(context, path, workspace),
                      child: Text(l10n.boardSetupConfigure),
                    ),
                  TextButton(
                    key: ValueKey('devices-usb-update-$path'),
                    onPressed: () => _write(context, path, BoardAction.update),
                    child: Text(l10n.boardSetupUpdate),
                  ),
                  TextButton(
                    key: ValueKey('devices-usb-repair-$path'),
                    onPressed: () => _write(context, path, BoardAction.repair),
                    child: Text(l10n.boardSetupRepair),
                  ),
                ],
                if (board == null)
                  FilledButton.tonal(
                    key: ValueKey('devices-usb-connect-$path'),
                    onPressed: () => _start(context, path),
                    child: Text(l10n.devicesUsbConnect),
                  )
                else
                  TextButton(
                    key: ValueKey('devices-usb-stop-$path'),
                    onPressed: () => host.stop(path),
                    child: Text(l10n.devicesUsbStop),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _role(AppLocalizations l10n, BoardUsbRole? role) => switch (role) {
    BoardUsbRole.flashUart => l10n.devicesUsbRoleFlash,
    BoardUsbRole.nativeUsb => l10n.devicesUsbRoleNative,
    null => l10n.devicesUsbRoleUnknown,
  };

  /// Why a port did not open, as the person can act on it: the installer's own words for the same refusals.
  static String _problem(AppLocalizations l10n, UsbSerialProblem problem) => switch (problem) {
    UsbSerialProblem.inUse => l10n.boardInstallPortInUse,
    UsbSerialProblem.accessDenied => l10n.boardInstallPortDenied,
    UsbSerialProblem.driverMissing => l10n.boardInstallDriverMissing,
    UsbSerialProblem.gone => l10n.boardInstallPortGone,
    UsbSerialProblem.timedOut || UsbSerialProblem.failed => l10n.devicesUsbFailed,
  };

  /// #4466 -- installing is a task: a side panel at the desk, a sheet on a phone. #5127: updating and repairing too.
  /// #5257: one that closes with another action (Install in place of an update the board cannot take) opens that.
  Future<void> _write(BuildContext context, String path, BoardAction action, {BoardInstallRecord? kept}) async {
    final next = await showTask<BoardAction>(
      context,
      size: TaskSize.standard,
      sessionKey: ('board-${action.name}', path),
      builder: (_) => BoardInstallTask(path: path, action: action, kept: kept),
    );
    if (!context.mounted) return;
    changed();
    if (next != null) await _write(context, path, next);
  }

  /// #5127 -- configuring the board on [path] for the business [workspaceId].
  Future<void> _configure(BuildContext context, String path, String workspaceId) => showTask<void>(
    context,
    size: TaskSize.standard,
    sessionKey: ('board-configure', path),
    builder: (_) => BoardConfigureTask(path: path, workspaceId: workspaceId),
  );

  /// A refused port says so on its row; a port that cannot be opened says so once.
  Future<void> _start(BuildContext context, String path) async {
    final started = await host.connect(path);
    if (!context.mounted) return;
    // a refusal the port gave is said on its row; anything else once
    if (started == UsbLinkStart.failed && !host.problems.containsKey(path)) {
      AppSnack.error(context, context.l10n.devicesUsbFailed);
    }
  }
}
