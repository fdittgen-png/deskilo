// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- before a code exists for a board without Wi-Fi, this computer checks that the board on its cable is the board
// whose QR was scanned (its answer to a one-time challenge, board_proof.dart) and that it reaches the installation the
// board's streams go to. Only the device the board is plugged into can check it: any other is told which device to use.
// Each wait is bounded by this device's waits (pairing_waits.dart), and each way it stops has its own reason. After the
// code is given, the wait for the board to take it is bounded too.
import 'dart:async';
import 'dart:math';

import '../trace/trace_logger.dart';
import 'board_proof.dart';
import 'device_board.dart';
import 'device_code.dart';
import 'pairing_waits.dart';
import 'usb_link_host.dart';

/// Why connecting a board stopped before it was done.
enum PairingStop {
  /// This device hosts no board (a phone or the web): the board is checked on the device it is plugged into.
  otherDevice,

  /// No board on this device's cables is the board scanned.
  noRelay,

  /// A port could not be opened: another app holds it, or the cable is loose.
  portBusy,

  /// The installation could not be reached, or refused to answer.
  serverFailure,

  /// The board on the cable claims the scanned id but does not prove it, or goes to another installation.
  refused,

  /// Nothing answered within the wait.
  timedOut,
}

/// What the check found: the port of the verified board, or why it stopped.
typedef UsbBoardCheck = ({String? path, PairingStop? stop});

/// Checks the board [code] names on [host]'s cables, within [waits]: every connected board is challenged at once, and
/// the one whose answer proves the QR's id and hash is the board; then the installation must answer.
Future<UsbBoardCheck> checkUsbBoard({
  required UsbLinkHost host,
  required DeviceCode code,
  required PairingWaits waits,
  Random? random,
}) async {
  UsbBoardCheck stop(PairingStop why) => (path: null, stop: why);
  final id = code.id, hash = code.secretHash;
  if (!host.available) return stop(PairingStop.otherDevice);
  if (id == null || hash == null) return stop(PairingStop.refused);
  final paths = [for (final e in host.boards.entries) if (!e.value.outdated) e.key];
  if (paths.isEmpty) return stop(host.busy.isNotEmpty ? PairingStop.portBusy : PairingStop.noRelay);
  final challenge = newBoardChallenge(random);
  final verified = Completer<String?>();
  var silent = false, refused = false;
  Future<void> ask(String path) async {
    final answer = await host.challenge(path, challenge, within: waits.handshake);
    if (answer == null) {
      silent = true;
      return;
    }
    final verdict = verifyBoardProof(
      challenge: challenge,
      answer: answer,
      id: id,
      secretHash: hash,
      installationHost: host.installation,
    );
    switch (verdict) {
      case BoardProofVerdict.verified:
        if (!verified.isCompleted) verified.complete(path);
      case BoardProofVerdict.refused:
        refused = true;
      case BoardProofVerdict.otherBoard:
        break;
    }
  }

  unawaited(Future.wait([for (final p in paths) ask(p)]).whenComplete(() {
    if (!verified.isCompleted) verified.complete(null);
  }));
  final path = await verified.future;
  if (path == null) {
    if (refused) return stop(PairingStop.refused);
    return stop(silent ? PairingStop.timedOut : PairingStop.noRelay);
  }
  return switch (await host.reachable(within: waits.reach)) {
    true => (path: path, stop: null),
    false => stop(PairingStop.serverFailure),
    null => stop(PairingStop.timedOut),
  };
}

/// What became of waiting for a board to take its code.
enum PairingClaim { taken, timedOut, serverFailure, cancelled }

/// Waits at most [within] for the board [deviceId] to appear among the business's boards ([boards], read every
/// [PairingWaits.claimPoll]): taken once it does; cancelled when [cancelled] says so; at the limit, timed out, or a
/// server failure when the last read failed.
Future<PairingClaim> waitForClaim({
  required Future<List<TillBoard>> Function() boards,
  required String deviceId,
  required Duration within,
  required bool Function() cancelled,
}) async {
  // the reads the wait holds: one now, then one each poll until the limit
  final reads = 1 + within.inMilliseconds ~/ PairingWaits.claimPoll.inMilliseconds;
  var failed = false;
  for (var i = 0; i < reads; i++) {
    if (i > 0) await Future<void>.delayed(PairingWaits.claimPoll);
    if (cancelled()) return PairingClaim.cancelled;
    try {
      final list = await boards();
      failed = false;
      if (list.any((b) => b.deviceId.toLowerCase() == deviceId.toLowerCase())) return PairingClaim.taken;
    } on Object catch (e, st) {
      // a read that fails is tried again until the wait ends; the last one decides what is said
      TraceLogger.instance.warn('devices', 'the boards could not be read while a board takes its code', error: e, stackTrace: st);
      failed = true;
    }
  }
  if (cancelled()) return PairingClaim.cancelled;
  return failed ? PairingClaim.serverFailure : PairingClaim.timedOut;
}
