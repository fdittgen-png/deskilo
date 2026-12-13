// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the first-install package the app flashes: read from install.json, refused for another board or chip, and
// each downloaded image checked by its length and SHA-256 before a byte is written.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(int n, int seed) => Uint8List.fromList(List.generate(n, (i) => (i * 13 + seed) & 0xff));

final _boot = _bytes(3000, 1), _app = _bytes(9000, 2);

String _json({String chip = 'esp32', int format = 1, String bootFile = 'bootloader.bin', int bootOffset = 0x1000}) =>
    jsonEncode({
      'format': format,
      'profile': 'ideaspark_st7789_v1',
      'chip': chip,
      'version': '1.5.0',
      'commit': 'a' * 40,
      'images': [
        {'offset': bootOffset, 'file': bootFile, 'size': _boot.length, 'sha256': sha256.convert(_boot).toString()},
        {'offset': 0x20000, 'file': 'deskilo_till.bin', 'size': _app.length, 'sha256': sha256.convert(_app).toString()},
      ],
    });

Matcher _refused(FirmwarePackageProblem p) =>
    throwsA(isA<FirmwarePackageRefused>().having((e) => e.problem, 'problem', p));

void main() {
  test('a package for the board gives its images in flash order, each where the build put it', () {
    final p = readFirmwarePackage(_json());
    expect(p.chip, EspChip.esp32);
    final images = p.imagesFor(
      boardProfile: 'ideaspark_st7789_v1',
      boardChip: EspChip.esp32,
      files: {'bootloader.bin': _boot, 'deskilo_till.bin': _app},
    );
    expect(images.map((i) => i.offset), [0x1000, 0x20000]);
    expect(images.last.bytes, _app);
  });

  test('a package for another board model or chip is refused before anything is written', () {
    final p = readFirmwarePackage(_json());
    final files = {'bootloader.bin': _boot, 'deskilo_till.bin': _app};
    expect(
      () => p.imagesFor(boardProfile: 'lcdwiki_e32r40t_v1', boardChip: EspChip.esp32, files: files),
      _refused(FirmwarePackageProblem.otherBoard),
    );
    expect(
      () => p.imagesFor(boardProfile: 'ideaspark_st7789_v1', boardChip: EspChip.esp32p4, files: files),
      _refused(FirmwarePackageProblem.otherChip),
    );
  });

  test('a downloaded image that is not what was built, or is missing, is refused', () {
    final p = readFirmwarePackage(_json());
    final changed = Uint8List.fromList(_app)..[100] ^= 1;
    expect(
      () => p.imagesFor(
        boardProfile: 'ideaspark_st7789_v1',
        boardChip: EspChip.esp32,
        files: {'bootloader.bin': _boot, 'deskilo_till.bin': changed},
      ),
      _refused(FirmwarePackageProblem.imageChanged),
    );
    expect(
      () =>
          p.imagesFor(boardProfile: 'ideaspark_st7789_v1', boardChip: EspChip.esp32, files: {'bootloader.bin': _boot}),
      _refused(FirmwarePackageProblem.imageChanged),
    );
  });

  test('a file that is no package of this format is unreadable, never half read', () {
    expect(() => readFirmwarePackage('not json'), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(format: 2)), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(chip: 'esp32s3')), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(bootFile: '../x.bin')), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(bootOffset: 0x1200)), _refused(FirmwarePackageProblem.unreadable));
  });
}
