// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board installed from the app in one go, against the fake ROM loader: the package's images and the settings
// land where they go and the board restarts on them; a package for another chip or board model writes nothing, and a
// write that does not read back leaves the board in its download mode, not restarted on it (made-up values only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_settings.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_esp32.dart';

Uint8List _bytes(int n, int seed) => Uint8List.fromList(List.generate(n, (i) => (i * 17 + seed) & 0xff));

final _files = {
  'bootloader.bin': _bytes(5000, 1),
  'partition-table.bin': _bytes(3072, 2),
  'deskilo_till.bin': _bytes(40000, 3),
};
const _offsets = {'bootloader.bin': 0x1000, 'partition-table.bin': 0x8000, 'deskilo_till.bin': 0x20000};

FirmwarePackage _package({int tableAt = 0x8000}) => readFirmwarePackage(
  jsonEncode({
    'format': 1,
    'profile': 'ideaspark_st7789_v1',
    'chip': 'esp32',
    'version': '1.5.0',
    'images': [
      for (final MapEntry(key: f, value: b) in _files.entries)
        {
          'offset': f == 'partition-table.bin' ? tableAt : _offsets[f],
          'file': f,
          'size': b.length,
          'sha256': sha256.convert(b).toString(),
        },
    ],
  }),
);

const _settings = BoardSettings(
  role: BoardRole.tag,
  language: 'de',
  networks: [(name: 'Studio', password: 'not-a-real-pass')],
  server: 'https://example.invalid',
  publicKey: 'public-test-key',
);

void main() {
  test('the firmware and the settings land where they go, are read back, and the board restarts on them', () async {
    final board = FakeEsp32();
    final steps = <BoardInstallStep>[];
    await installBoard(board, (
      package: _package(),
      files: _files,
      boardProfile: 'ideaspark_st7789_v1',
      settings: _settings,
    ), step: steps.add);
    for (final MapEntry(key: f, value: b) in _files.entries) {
      expect(board.flash.sublist(_offsets[f]!, _offsets[f]! + b.length), b, reason: f);
    }
    final settings = _settings.image();
    expect(board.flash.sublist(boardSettingsOffset, boardSettingsOffset + boardSettingsSize), settings.bytes);
    expect(board.baud, 460800);
    expect(board.restarts, 1);
    expect(steps, BoardInstallStep.values);
  });

  test('without settings the board keeps the ones it holds', () async {
    final board = FakeEsp32();
    board.flash.fillRange(boardSettingsOffset, boardSettingsOffset + 16, 0x42);
    await installBoard(board, (
      package: _package(),
      files: _files,
      boardProfile: 'ideaspark_st7789_v1',
      settings: null,
    ));
    expect(board.flash.sublist(boardSettingsOffset, boardSettingsOffset + 16), List.filled(16, 0x42));
  });

  test('a package for another chip or board model writes nothing', () async {
    final other = FakeEsp32()..chipMagic = 0x12345678;
    await expectLater(
      installBoard(other, (package: _package(), files: _files, boardProfile: 'ideaspark_st7789_v1', settings: null)),
      throwsA(isA<FirmwarePackageRefused>().having((e) => e.problem, 'problem', FirmwarePackageProblem.otherChip)),
    );
    expect(other.ops, isNot(contains(EspOp.flashBegin)));
    final model = FakeEsp32();
    await expectLater(
      installBoard(model, (package: _package(), files: _files, boardProfile: 'lcdwiki_e32r40t_v1', settings: null)),
      throwsA(isA<FirmwarePackageRefused>().having((e) => e.problem, 'problem', FirmwarePackageProblem.otherBoard)),
    );
    expect(model.ops, isNot(contains(EspOp.flashBegin)));
    expect(model.restarts, 0);
  });

  test('settings that would overwrite an image of the package are refused before a write', () async {
    final board = FakeEsp32();
    await expectLater(
      installBoard(board, (
        package: _package(tableAt: 0x9000),
        files: _files,
        boardProfile: 'ideaspark_st7789_v1',
        settings: _settings,
      )),
      throwsA(isA<BoardInstallOverlap>()),
    );
    expect(board.ops, isNot(contains(EspOp.flashBegin)));
  });

  test('a write that does not read back is said, and the board is not restarted on it', () async {
    final board = FakeEsp32()..corrupt = true;
    await expectLater(
      installBoard(board, (package: _package(), files: _files, boardProfile: 'ideaspark_st7789_v1', settings: null)),
      throwsA(isA<EspVerifyFailed>()),
    );
    expect(board.restarts, 0);
  });
}
