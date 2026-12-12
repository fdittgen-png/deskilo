// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board installed from the app in one go: the board put in its download mode and its chip read, the package
// checked against that chip and the board model the person named, the firmware and the settings written, each read back
// by the board's own MD5, and only then the board restarted. Whatever stops it is said with its step; a board whose write
// did not read back is never restarted on it.
import 'dart:typed_data';

import 'board_settings.dart';
import 'esp_rom_loader.dart';
import 'firmware_package.dart';

/// Where an install is.
enum BoardInstallStep { connecting, checking, writing, restarting, done }

/// The settings image overlaps an image of the package: the package is not one this app writes settings beside.
class BoardInstallOverlap implements Exception {
  const BoardInstallOverlap(this.offset);

  final int offset;

  @override
  String toString() => 'BoardInstallOverlap: the settings would overwrite the image at 0x${offset.toRadixString(16)}';
}

/// Installs [package] (its downloaded [files] by name) on the board at the end of [serial], for a board of [boardProfile],
/// with [settings] when given (none keeps what the board holds). [step] is told each step, [progress] the bytes written.
/// [baud] is the speed the write runs at once the board answers.
Future<void> installBoard({
  required EspSerial serial,
  required FirmwarePackage package,
  required Map<String, Uint8List> files,
  required String boardProfile,
  BoardSettings? settings,
  int baud = 460800,
  void Function(BoardInstallStep step)? step,
  void Function(int written, int total)? progress,
}) async {
  final loader = EspRomLoader(serial);
  try {
    step?.call(BoardInstallStep.connecting);
    await loader.connect();
    step?.call(BoardInstallStep.checking);
    final images = [
      ...package.imagesFor(boardProfile: boardProfile, boardChip: loader.chip, files: files),
      if (settings != null) settings.image(),
    ];
    _noOverlap(images);
    if (baud != 115200) await loader.changeBaudRate(baud);
    step?.call(BoardInstallStep.writing);
    await loader.flash(images, progress: progress);
    step?.call(BoardInstallStep.restarting);
    await loader.hardReset();
    step?.call(BoardInstallStep.done);
  } finally {
    await loader.close();
  }
}

void _noOverlap(List<EspImage> images) {
  final sorted = [...images]..sort((a, b) => a.offset.compareTo(b.offset));
  for (var i = 1; i < sorted.length; i++) {
    final previousEnd = sorted[i - 1].offset + sorted[i - 1].bytes.length;
    if (sorted[i].offset < previousEnd) throw BoardInstallOverlap(sorted[i].offset);
  }
}
