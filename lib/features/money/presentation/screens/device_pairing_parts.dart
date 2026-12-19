// SPDX-License-Identifier: AGPL-3.0-or-later
// #4454 -- what the found board's card offers the owner: the till it serves and the code that connects it.
// #5124 -- a board without Wi-Fi checked on this device's cable first, each way the check stops said in words; and the
// bounded wait for a board to take its code, with Wait again and Stop waiting.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/device_board.dart';
import '../../../../core/devices/usb_board_check.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/till_drawer.dart';
import '../../providers/till_drawer_providers.dart';
import '../till_layout/till_board_preview.dart';

/// #5124 -- why connecting a board stopped, in words.
String _pairingStopText(AppLocalizations l10n, PairingStop stop) => switch (stop) {
  PairingStop.otherDevice => l10n.devicePairingStopOtherDevice,
  PairingStop.noRelay => l10n.devicePairingStopNoRelay,
  PairingStop.portBusy => l10n.devicePairingStopPortBusy,
  PairingStop.serverFailure => l10n.devicePairingStopServerFailure,
  PairingStop.refused => l10n.devicePairingStopRefused,
  PairingStop.timedOut => l10n.devicePairingStopTimedOut,
};

/// #5124 -- the board's check on this device's cable: running, or why it stopped and (but on a device that hosts no
/// board) Try again.
class PairingCheckNotice extends StatelessWidget {
  const PairingCheckNotice({super.key, required this.stop, required this.onRetry});

  /// Null while the check runs.
  final PairingStop? stop;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stop = this.stop;
    if (stop == null) return Text(l10n.devicePairingChecking, key: const ValueKey('device-pairing-checking'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_pairingStopText(l10n, stop), key: ValueKey('device-pairing-stop-${stop.name}')),
        if (stop != PairingStop.otherDevice)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('device-pairing-retry'),
              onPressed: onRetry,
              child: Text(l10n.commonRetry),
            ),
          ),
      ],
    );
  }
}

/// #5124 -- the wait for the board to take its code: waiting (Stop waiting), taken, or ended without it (Wait again).
class PairingClaimStatus extends StatelessWidget {
  const PairingClaimStatus({
    super.key,
    required this.given,
    required this.claim,
    required this.onStop,
    required this.onWaitAgain,
  });

  final TillBoardCode given;

  /// Null while the wait runs.
  final PairingClaim? claim;
  final VoidCallback onStop, onWaitAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (text, action) = switch (claim) {
      null => (l10n.devicePairingWaitingClaim, (l10n.devicePairingStopWaiting, onStop)),
      PairingClaim.taken => (l10n.devicePairingClaimTaken, null),
      PairingClaim.serverFailure => (l10n.devicePairingStopServerFailure, (l10n.devicePairingWaitAgain, onWaitAgain)),
      PairingClaim.timedOut || PairingClaim.cancelled => (
        l10n.devicePairingClaimTimedOut(businessClockFormatOf(context).time(given.expiresAt)),
        (l10n.devicePairingWaitAgain, onWaitAgain),
      ),
    };
    return Column(
      key: ValueKey('device-pairing-claim-${claim?.name ?? 'waiting'}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap.small(),
        Text(text),
        if (action case (final label, final onPressed))
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(key: const ValueKey('device-pairing-claim-action'), onPressed: onPressed, child: Text(label)),
          ),
      ],
    );
  }
}

class PairingTillChoice extends ConsumerWidget {
  const PairingTillChoice({
    super.key,
    required this.workspaceId,
    required this.tillId,
    required this.onTill,
    required this.onGetCode,
    this.connectsItself = false,
  });

  final String workspaceId;
  final String? tillId;
  final ValueChanged<String?> onTill;
  final VoidCallback? onGetCode;

  /// #4734 -- a board without a touchscreen: the button connects it, no code is shown to type.
  final bool connectsItself;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<List<DrawerTill>>.part(
      value: ref.watch(tillDrawerProvider(workspaceId)),
      onRetry: () => ref.invalidate(tillDrawerProvider(workspaceId)),
      data: (tills) {
        final active = [for (final t in tills) if (t.active) t];
        if (active.isEmpty) return Text(l10n.devicePairingNoTill, key: const ValueKey('device-pairing-no-till'));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdownField<String>(
              key: const ValueKey('device-pairing-till'),
              value: tillId,
              label: l10n.devicePairingTillPick,
              items: [for (final t in active) (t.id, t.name)],
              onChanged: onTill,
            ),
            const FormGap.small(),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                // #4455 -- what a board will draw of the chosen till's layout, before it is connected
                if (active.where((t) => t.id == tillId).firstOrNull case final till?)
                  TextButton(
                    key: const ValueKey('device-pairing-preview'),
                    onPressed: () => showTillBoardPreview(context, workspaceId: workspaceId, tillId: till.id, tillName: till.name),
                    child: Text(l10n.devicePairingPreview),
                  ),
                FilledButton(
                  key: const ValueKey('device-pairing-get-code'),
                  onPressed: onGetCode,
                  child: Text(connectsItself ? l10n.mcpConsentApprove : l10n.devicePairingGetCode),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class PairingGivenCode extends StatelessWidget {
  const PairingGivenCode({super.key, required this.given, required this.busy, required this.onWithdraw, this.connectsItself = false});

  final TillBoardCode given;

  /// #4734 -- a board without a touchscreen connects itself: nothing is typed on it.
  final bool connectsItself;
  final bool busy;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final time = businessClockFormatOf(context).time(given.expiresAt);
    return Column(
      key: const ValueKey('device-pairing-code-given'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (connectsItself)
          Text(l10n.devicePairingConnectsItself(time), key: const ValueKey('device-pairing-connects-itself'))
        else ...[
          SelectableText(l10n.devicePairingCode(given.code), style: theme.textTheme.titleLarge),
          Text(l10n.devicePairingCodeHint(time), style: theme.textTheme.bodySmall),
        ],
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const ValueKey('device-pairing-withdraw'),
            onPressed: busy ? null : onWithdraw,
            child: Text(l10n.devicePairingWithdraw),
          ),
        ),
      ],
    );
  }
}
