// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466, #4454 -- the board found from its QR code or its typed code: which board it is, and for the owner the till it
// serves and the code that connects it.
// #5124 -- a board without Wi-Fi is given no code until this device proved, over its cable, that the board on it is the
// board scanned and that the installation answers; on a device that hosts no board the owner is told which device to
// use. A board that connects itself (no touchscreen, or a touch board set to `auto`: its QR names a one-time value) is
// waited for, within this device's waits; a code given and not yet taken is shown again when the board is scanned again,
// never asked for twice.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/devices/device_board.dart';
import '../../../../core/devices/device_code.dart';
import '../../../../core/devices/pairing_waits.dart';
import '../../../../core/devices/usb_board_check.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/usb_link_providers.dart';
import 'device_pairing_parts.dart';
import 'till_board_list.dart';

class DevicePairingFound extends ConsumerStatefulWidget {
  const DevicePairingFound({super.key, required this.code, required this.workspaceId});

  final DeviceCode code;

  /// The business the owner connects the board to; null when the person is not its owner (nothing is offered).
  final String? workspaceId;

  @override
  ConsumerState<DevicePairingFound> createState() => _DevicePairingFoundState();
}

/// The card's state, apart from the widget: the till chosen, the code given, the check on this device's cable and the
/// wait for the board to take its code. [_waitRun] ends a wait that is no longer the current one.
class _PairingFlow extends ChangeNotifier {
  _PairingFlow({required this.code, required this.workspaceId, required this.ref, required this.onFailure});

  final DeviceCode code;
  final String? workspaceId;
  final WidgetRef ref;

  /// A board command refused or failed: said by the card.
  final void Function(Object error) onFailure;

  String? tillId;
  TillBoardCode? given;
  bool busy = false;

  /// The check on this device's cable: not run, running, or what it found.
  bool checking = false;
  UsbBoardCheck? check;

  /// The wait for the board to take its code: running, or how it ended.
  bool waiting = false;
  PairingClaim? claim;
  int _waitRun = 0;
  bool _ended = false;

  bool get usb => code.profile.networkSetup == BoardNetworkSetup.usbHost;
  bool get waitsForClaim => usb || code.connectsItself;

  void _changed() {
    if (!_ended) notifyListeners();
  }

  /// A code given and not yet taken comes back and is waited for again; a board on a cable is checked.
  void start() {
    final ws = workspaceId, id = code.id;
    if (ws == null || id == null || !code.connectable) return;
    given = ref.read(pendingBoardCodesProvider).of(ws, id, ref.read(realClockProvider).now());
    if (given != null) {
      if (waitsForClaim) unawaited(Future.microtask(waitForBoard));
    } else if (usb) {
      unawaited(Future.microtask(runCheck));
    }
  }

  @override
  void dispose() {
    _ended = true;
    _waitRun++;
    super.dispose();
  }

  void chooseTill(String? id) {
    tillId = id;
    _changed();
  }

  Future<PairingWaits> _waits() async {
    try {
      return await ref.read(pairingWaitsProvider.future);
    } on Object catch (e, st) {
      // this device's waits unreadable: their defaults bound the wait, never no bound at all
      TraceLogger.instance.warn('devices', 'the pairing waits could not be read', error: e, stackTrace: st);
      return const PairingWaits();
    }
  }

  Future<void> runCheck() async {
    if (_ended) return;
    checking = true;
    check = null;
    _changed();
    final host = ref.read(usbLinkHostProvider);
    // a device that hosts no board waits for nothing: it is told at once which device to use
    final waits = host.available ? await _waits() : const PairingWaits();
    final result = await checkUsbBoard(host: host, code: code, waits: waits);
    if (_ended) return;
    checking = false;
    check = result;
    _changed();
  }

  Future<void> waitForBoard() async {
    final ws = workspaceId, id = code.id;
    if (_ended || ws == null || id == null) return;
    final run = ++_waitRun;
    waiting = true;
    claim = null;
    _changed();
    final port = ref.read(tillBoardPortProvider);
    final within = (await _waits()).claim;
    final ended = await waitForClaim(
      boards: () => port.boards(ws),
      deviceId: id,
      within: within,
      cancelled: () => _ended || run != _waitRun,
    );
    if (_ended || run != _waitRun) return;
    waiting = false;
    claim = ended;
    _changed();
    if (ended == PairingClaim.taken) {
      ref.read(pendingBoardCodesProvider).drop(ws, id);
      ref.invalidate(connectedTillBoardsProvider(ws));
    }
  }

  void stopWaiting() {
    _waitRun++;
    waiting = false;
    claim = PairingClaim.cancelled;
    _changed();
  }

  Future<void> _run(Future<void> Function(TillBoardPort port) command) async {
    busy = true;
    _changed();
    try {
      await command(ref.read(tillBoardPortProvider));
    } on Object catch (e, st) {
      // the code itself is never traced: only that the command was refused or failed
      TraceLogger.instance.log(TraceLevel.info, 'till', 'a till board code refused or failed', error: e, stackTrace: st);
      if (!_ended) onFailure(e);
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> getCode(String ws) => _run((port) async {
    final got = await port.code(ws, tillId!, code);
    ref.read(pendingBoardCodesProvider).keep(ws, code.id!, got);
    if (_ended) return;
    given = got;
    _changed();
    if (waitsForClaim) unawaited(waitForBoard());
  });

  Future<void> withdraw(String ws, TillBoardCode code) => _run((port) async {
    await port.cancelCode(code.id);
    ref.read(pendingBoardCodesProvider).drop(ws, this.code.id!);
    _waitRun++;
    waiting = false;
    claim = null;
    given = null;
  });
}

class _DevicePairingFoundState extends ConsumerState<DevicePairingFound> {
  late final _PairingFlow _flow = _PairingFlow(
    code: widget.code,
    workspaceId: widget.workspaceId,
    ref: ref,
    onFailure: (e) {
      if (mounted) AppSnack.error(context, tillBoardFailureText(context.l10n, e));
    },
  );

  DeviceCode get _code => widget.code;

  @override
  void initState() {
    super.initState();
    _flow.start();
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  /// What the card offers for connecting the board: a scan for a typed code, the new firmware for an older QR, for the
  /// owner the check of a board on this device's cable, the till and the code, and nothing for anyone else.
  Widget _connect(BuildContext context, String? workspaceId) {
    final l10n = context.l10n;
    final code = _code, f = _flow;
    if (code.id == null) return Text(l10n.devicePairingScanToConnect, key: const ValueKey('device-pairing-scan-to-connect'));
    if (!code.connectable) return Text(l10n.devicePairingNeedsFirmware, key: const ValueKey('device-pairing-needs-firmware'));
    if (workspaceId == null) return const SizedBox.shrink();
    if (f.given case final given?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PairingGivenCode(
            given: given,
            connectsItself: code.connectsItself,
            busy: f.busy,
            onWithdraw: () => f.withdraw(workspaceId, given),
          ),
          if (f.waitsForClaim && (f.waiting || f.claim != null))
            PairingClaimStatus(given: given, claim: f.waiting ? null : f.claim, onStop: f.stopWaiting, onWaitAgain: f.waitForBoard),
        ],
      );
    }
    if (f.usb && (f.checking || f.check?.path == null)) {
      return PairingCheckNotice(stop: f.checking ? null : f.check?.stop, onRetry: f.runCheck);
    }
    return PairingTillChoice(
      workspaceId: workspaceId,
      tillId: f.tillId,
      onTill: f.chooseTill,
      connectsItself: code.connectsItself,
      onGetCode: f.busy || f.tillId == null ? null : () => f.getCode(workspaceId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final code = _code;
    return Card(
      key: const ValueKey('device-pairing-found'),
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.devicePairingFound, style: theme.textTheme.titleMedium),
            const FormGap.small(),
            Text(l10n.devicePairingBoard(code.shortId, code.profile.model)),
            Text(l10n.devicePairingFingerprint(code.fingerprintShown)),
            // #4906 -- a board put on its network only over USB claims a code once it is on it: said before the code
            // #4906 -- a board without Wi-Fi reaches the business through a computer: how, before its code
            if (code.profile.networkSetup case BoardNetworkSetup.usbTool || BoardNetworkSetup.usbHost) ...[
              const FormGap.small(),
              if (code.profile.networkSetup == BoardNetworkSetup.usbHost)
                Text(l10n.devicePairingUsbHost, key: const ValueKey('device-pairing-usb-host'))
              else
                Text(l10n.devicePairingNetworkByUsb, key: const ValueKey('device-pairing-network-by-usb')),
            ],
            const FormGap(),
            ListenableBuilder(listenable: _flow, builder: (context, _) => _connect(context, widget.workspaceId)),
          ],
        ),
      ),
    );
  }
}
