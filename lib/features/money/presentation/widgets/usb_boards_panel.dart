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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/board_usb_ids.dart';
import '../../../../core/devices/usb_link_host.dart';
import '../../../../core/devices/usb_port_info.dart';
import '../../../../core/devices/usb_serial_refusal.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/board_install_providers.dart';
import '../../providers/usb_link_providers.dart';
import 'board_install_task.dart';
import 'pairing_waits_sheet.dart';

class UsbBoardsPanel extends ConsumerWidget {
  const UsbBoardsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(usbLinkHostProvider);
    if (!host.available) return const SizedBox.shrink();
    final installable = ref.watch(boardInstallerProvider) != null;
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) => _Panel(host: host, installable: installable),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.host, required this.installable});

  final UsbLinkHost host;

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
              onPressed: () => host.forget(id),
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
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: board == null
                ? Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (installable)
                        TextButton(
                          key: ValueKey('devices-usb-install-$path'),
                          onPressed: () => _install(context, path),
                          child: Text(l10n.boardInstallOpen),
                        ),
                      FilledButton.tonal(
                        key: ValueKey('devices-usb-connect-$path'),
                        onPressed: () => _start(context, path),
                        child: Text(l10n.devicesUsbConnect),
                      ),
                    ],
                  )
                : TextButton(
                    key: ValueKey('devices-usb-stop-$path'),
                    onPressed: () => host.stop(path),
                    child: Text(l10n.devicesUsbStop),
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

  /// #4466 -- installing is a task: a side panel at the desk, a sheet on a phone.
  Future<void> _install(BuildContext context, String path) => showTask<void>(
    context,
    size: TaskSize.standard,
    sessionKey: ('board-install', path),
    builder: (_) => BoardInstallTask(path: path),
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
