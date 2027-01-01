// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the first-install package the app flashes: read from install.json, refused for another board or chip, and
// each downloaded image checked by its length and SHA-256 before a byte is written. #5257 -- a program that does not
// begin as one, and a partition table that is none or does not hold on its flash, are refused too.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/device_code.dart' show BoardProfile;
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:deskilo/core/devices/esp_rom/partition_table.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';

final _boot = programImage(3000, 1), _app = programImage(9000, 2);
final _table = partitionTableImage(partitionsOf(BoardProfile.ideaspark));

String _json({
  String chip = 'esp32',
  int format = 1,
  String bootFile = 'bootloader.bin',
  int bootOffset = 0x1000,
  Map<String, Object?> flash = flashFields,
}) =>
    jsonEncode({
      'format': format,
      'profile': 'ideaspark_st7789_v1',
      'chip': chip,
      'version': '1.5.0',
      'commit': 'a' * 40,
      ...flash,
      'images': [
        {'offset': bootOffset, 'file': bootFile, 'size': _boot.length, 'sha256': sha256.convert(_boot).toString()},
        {'offset': 0x8000, 'file': 'table.bin', 'size': _table.length, 'sha256': sha256.convert(_table).toString()},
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
      files: {'bootloader.bin': _boot, 'table.bin': _table, 'deskilo_till.bin': _app},
    );
    expect(images.map((i) => i.offset), [0x1000, 0x8000, 0x20000]);
    expect(images.last.bytes, _app);
  });

  test('a package for another board model or chip is refused before anything is written', () {
    final p = readFirmwarePackage(_json());
    final files = {'bootloader.bin': _boot, 'table.bin': _table, 'deskilo_till.bin': _app};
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
        files: {'bootloader.bin': _boot, 'table.bin': _table, 'deskilo_till.bin': changed},
      ),
      _refused(FirmwarePackageProblem.imageChanged),
    );
    expect(
      () =>
          p.imagesFor(boardProfile: 'ideaspark_st7789_v1', boardChip: EspChip.esp32, files: {'bootloader.bin': _boot, 'table.bin': _table}),
      _refused(FirmwarePackageProblem.imageChanged),
    );
  });

  test('a file that is no package of this format is unreadable, never half read', () {
    expect(() => readFirmwarePackage('not json'), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(format: 2)), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(chip: 'esp32s3')), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(bootFile: '../x.bin')), _refused(FirmwarePackageProblem.unreadable));
    expect(() => readFirmwarePackage(_json(bootOffset: 0x1200)), _refused(FirmwarePackageProblem.unreadable));
    // #5257: one that does not say the flash it was built for is an older package
    for (final flash in [
      const <String, Object?>{},
      {...flashFields}..remove('flash_mode'),
      {...flashFields}..remove('idf_version'),
      {...flashFields, 'flash_size': 'detect'},
      {...flashFields, 'flash_size': 4},
    ]) {
      expect(() => readFirmwarePackage(_json(flash: flash)), _refused(FirmwarePackageProblem.unreadable), reason: '$flash');
    }
  });

  group('#5257 the images are read before a write', () {
    List<EspImage> images({Uint8List? boot, Uint8List? table, Uint8List? app, int? tableAt = 0x8000}) {
      final files = {'boot': boot ?? _boot, 'table': table ?? _table, 'app': app ?? _app};
      return FirmwarePackage(
        profile: 'ideaspark_st7789_v1',
        chip: EspChip.esp32,
        version: '1.5.0',
        flashSize: 4 * 1024 * 1024,
        flashMode: 'dio',
        idfVersion: '5.5.6',
        images: [
          for (final (name, at) in [('boot', 0x1000), ('table', tableAt), ('app', 0x20000)])
            if (at != null)
              (offset: at, file: name, size: files[name]!.length, sha256: sha256.convert(files[name]!).toString()),
        ],
      ).imagesFor(boardProfile: 'ideaspark_st7789_v1', boardChip: EspChip.esp32, files: files);
    }

    test('a bootloader or a program that does not begin as one', () {
      expect(images(), hasLength(3));
      final blank = Uint8List(3000)..fillRange(0, 3000, 0xff);
      expect(() => images(boot: blank), _refused(FirmwarePackageProblem.badHeader));
      expect(() => images(app: blank), _refused(FirmwarePackageProblem.badHeader));
    });

    test('a partition table that is missing, is none, was changed, or does not hold on the flash', () {
      List<FlashPartition> moved(String name, {int? offset, int? size}) => [
        for (final p in partitionsOf(BoardProfile.ideaspark))
          if (p.name == name)
            (name: p.name, type: p.type, subtype: p.subtype, offset: offset ?? p.offset, size: size ?? p.size)
          else
            p,
      ];
      expect(() => images(tableAt: null), _refused(FirmwarePackageProblem.badPartitionTable));
      for (final (why, table) in [
        ('none', Uint8List(3072)),
        ('erased', Uint8List(3072)..fillRange(0, 3072, 0xff)),
        ('not what its MD5 says', Uint8List.fromList(_table)..[5] ^= 0x10),
        ('a program off its 64 KB', partitionTableImage(moved('ota_0', offset: 0x21000, size: 0x10000))),
        ('data off its 4 KB', partitionTableImage(moved('journal', offset: 0x366800, size: 0x1000))),
        ('two parts on one place', partitionTableImage(moved('attempts', offset: 0x35f000))),
        ('past the end of the flash', partitionTableImage(moved('journal', size: 0x9b000))),
        ('over the table itself', partitionTableImage(moved('nvs', offset: 0x8000, size: 0x1000))),
        ('a program larger than its part', partitionTableImage(moved('ota_0', size: 0x2000))),
      ]) {
        expect(() => images(table: table), _refused(FirmwarePackageProblem.badPartitionTable), reason: why);
      }
    });
  });
}
