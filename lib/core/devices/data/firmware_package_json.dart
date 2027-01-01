// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- install.json read into a [FirmwarePackage]: format 1 only, a known chip, and every image a plain file name at a
// 4 KiB sector. Anything else is unreadable, never half read. #5257: a package that does not say the flash it was built
// for (an older one) is unreadable too.
import 'dart:convert';

import '../esp_rom/esp_rom_loader.dart';
import '../esp_rom/firmware_package.dart';

/// Reads [json] (install.json's text). Throws [FirmwarePackageRefused] (unreadable) when it is not a package of format 1.
FirmwarePackage readFirmwarePackage(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException catch (e, st) {
    Error.throwWithStackTrace(FirmwarePackageRefused(FirmwarePackageProblem.unreadable, e.message), st);
  }
  if (decoded case {
    'format': 1,
    'profile': final String profile,
    'chip': final String chipName,
    'version': final String version,
    'flash_size': final String flashSize,
    'flash_mode': final String flashMode,
    'idf_version': final String idfVersion,
    'images': final List<Object?> rows,
  }) {
    final chip = switch (chipName) {
      'esp32' => EspChip.esp32,
      'esp32p4' => EspChip.esp32p4,
      _ => null,
    };
    final size = _flashBytes(flashSize);
    final images = [for (final row in rows) ?_image(row)];
    if (chip != null && size != null && images.isNotEmpty && images.length == rows.length) {
      return FirmwarePackage(
        profile: profile,
        chip: chip,
        version: version,
        flashSize: size,
        flashMode: flashMode,
        idfVersion: idfVersion,
        images: images,
      );
    }
  }
  throw const FirmwarePackageRefused(FirmwarePackageProblem.unreadable);
}

/// #5257 -- a flash size as esptool writes it (4MB, 16MB) in bytes; null for anything else.
int? _flashBytes(String text) => switch (RegExp(r'^(\d{1,3})MB$').firstMatch(text)?.group(1)) {
  final mebibytes? => int.parse(mebibytes) * 1024 * 1024,
  null => null,
};

FirmwarePackageImage? _image(Object? row) {
  if (row
      case {
        'offset': final int offset,
        'file': final String file,
        'size': final int size,
        'sha256': final String sha256,
      }
      when offset % 0x1000 == 0 && size >= 0 && !file.contains('/') && !file.contains(r'\') && file.isNotEmpty) {
    return (offset: offset, file: file, size: size, sha256: sha256.toLowerCase());
  }
  return null;
}
