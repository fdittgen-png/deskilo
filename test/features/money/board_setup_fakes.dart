// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466, #5127 -- an installer for the screens' tests: it records what it is asked, tells the steps it is given (each may
// hold until the test lets it go), reports a chip, asks the model question when told to, and ends with an error when
// given one (made-up values only).
import 'dart:async';

import 'package:deskilo/core/devices/board_readiness.dart';
import 'package:deskilo/core/devices/board_setup.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/esp_rom/board_held.dart';
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';

const fakeChip = (chip: EspChip.esp32, major: 3, minor: 0, mac: '24:0a:c4:12:34:56');

/// The steps of a write that runs to its end on a board on Wi-Fi.
const writeSteps = [
  BoardInstallStep.connecting,
  BoardInstallStep.checking,
  BoardInstallStep.backingUp,
  BoardInstallStep.writing,
  BoardInstallStep.verifying,
  BoardInstallStep.restarting,
  BoardInstallStep.done,
];

class FakeInstaller implements BoardInstaller {
  FakeInstaller({this.error, this.steps = writeSteps, this.holdAt, this.ask = false, this.held, this.left});

  final Object? error;
  final List<BoardInstallStep> steps;

  /// The step the run holds at until [release].
  final BoardInstallStep? holdAt;
  final _held = Completer<void>();

  /// Whether the model question is asked (a chip several models share).
  final bool ask;

  /// #5257 -- what the board holds, when the question whether it may go is asked.
  final BoardHeld? held;

  /// The write that stopped on the port.
  BoardInstallRecord? left;

  final calls = <(String, BoardInstallJob)>[];
  final configured = <(String, BoardReadyExpectation)>[];
  final answers = <BoardProfile?>[];
  final dropped = <String>[];
  final forgotten = <String>[];

  void release() => _held.complete();

  Future<void> _tell(BoardSetupEvents events) async {
    for (final s in steps) {
      if (s == BoardInstallStep.done && error != null) break;
      events.step?.call(s);
      events.progress?.call(1, 2);
      if (s == holdAt) await _held.future;
    }
    if (error case final e?) await Future<void>.error(e);
  }

  @override
  Future<void> run(String port, BoardInstallJob job, BoardSetupEvents events) async {
    calls.add((port, job));
    events.chip?.call(fakeChip);
    if (ask) {
      final named = await events.ask.model([BoardProfile.e32r40t, BoardProfile.ideaspark, BoardProfile.e32r28t], fakeChip);
      answers.add(named);
      if (named == null) throw const BoardWriteRefused(BoardWriteProblem.modelNotConfirmed);
    }
    if (held case final held?) {
      if (await events.ask.payment(held.boardId ?? '') ?? false) throw const BoardWriteRefused(BoardWriteProblem.salesKept);
      if (!await events.ask.erase(held)) throw const BoardWriteRefused(BoardWriteProblem.eraseNotConfirmed);
    }
    await _tell(events);
    left = null;
  }

  @override
  Future<void> configure(String port, BoardReadyExpectation expect, BoardSetupEvents events) async {
    configured.add((port, expect));
    await _tell(events);
  }

  @override
  Future<BoardInstallRecord?> unfinished(String port) async => left;

  @override
  Future<void> drop(String port) async {
    dropped.add(port);
    left = null;
  }

  @override
  Future<void> forgetBoard(String boardId) async => forgotten.add(boardId);
}
