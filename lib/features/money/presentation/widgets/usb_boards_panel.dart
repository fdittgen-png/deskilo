// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- Settings › Devices on a computer that can host a board on its cable: the ports a board may be on, and for each
// one connected, what it says of itself. A board without Wi-Fi reaches the business this way while the app stays open.
// Nothing shows where the platform has no serial port (the web, a phone).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/usb_link_host.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../providers/usb_link_providers.dart';

class UsbBoardsPanel extends ConsumerWidget {
  const UsbBoardsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(usbLinkHostProvider);
    if (!host.available) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) => _Panel(host: host),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.host});

  final UsbLinkHost host;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ports = {...host.ports(), ...host.boards.keys}.toList()..sort();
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
            if (ports.isEmpty)
              Text(
                l10n.devicesUsbNone,
                key: const ValueKey('devices-usb-none'),
              ),
            for (final path in ports) _row(context, path, host.boards[path]),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String path, UsbLinkBoard? board) {
    final l10n = context.l10n;
    final hello = board?.hello;
    final said = hello == null ? l10n.devicesUsbWaiting : l10n.devicesUsbBoard(hello.id, hello.firmware ?? '—');
    // a column, not a tile with a trailing button: the button keeps its words on a phone's width
    return Padding(
      key: ValueKey('devices-usb-$path'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(path, style: Theme.of(context).textTheme.bodyLarge),
          if (board != null)
            Text(said, key: ValueKey('devices-usb-said-$path')),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: board == null
                ? FilledButton.tonal(
                    key: ValueKey('devices-usb-connect-$path'),
                    onPressed: () => _start(context, path),
                    child: Text(l10n.devicesUsbConnect),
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

  void _start(BuildContext context, String path) {
    if (!host.start(path)) {
      AppSnack.error(context, context.l10n.devicesUsbFailed);
    }
  }
}
