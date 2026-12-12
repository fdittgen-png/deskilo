// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board's first install as CI packages it (firmware/till/tools/package_install.py): install.json names the
// board profile, the chip, the version and every image with where it goes, its length and its SHA-256. The app reads it,
// refuses a package for another board or chip, and checks each image's SHA-256 before a byte is written: a download that
// is not what was built never reaches the board.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'esp_rom_loader.dart';

/// Why a package is not flashed.
enum FirmwarePackageProblem {
  /// install.json is not a package this app reads.
  unreadable,

  /// The package is for another board model.
  otherBoard,

  /// The board's chip is not the package's.
  otherChip,

  /// An image is not what the package says it is (its length or SHA-256).
  imageChanged,
}

class FirmwarePackageRefused implements Exception {
  const FirmwarePackageRefused(this.problem, [this.detail = '']);

  final FirmwarePackageProblem problem;
  final String detail;

  @override
  String toString() => 'FirmwarePackageRefused: ${problem.name} $detail';
}

/// One image the package names.
typedef FirmwarePackageImage = ({int offset, String file, int size, String sha256});

/// A board's first install, read from its install.json.
class FirmwarePackage {
  const FirmwarePackage({required this.profile, required this.chip, required this.version, required this.images});

  /// Reads [json] (install.json's text). Throws [FirmwarePackageRefused] when it is not a package of format 1.
  factory FirmwarePackage.parse(String json) {
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      if (m['format'] != 1) throw const FormatException('format');
      final chip = switch (m['chip']) {
        'esp32' => EspChip.esp32,
        'esp32p4' => EspChip.esp32p4,
        _ => throw const FormatException('chip'),
      };
      final images = [
        for (final i in m['images'] as List)
          (
            offset: (i as Map)['offset'] as int,
            file: i['file'] as String,
            size: i['size'] as int,
            sha256: (i['sha256'] as String).toLowerCase(),
          ),
      ];
      if (images.isEmpty ||
          images.any((i) => i.file.contains('/') || i.file.contains('\\') || i.offset % 0x1000 != 0)) {
        throw const FormatException('images');
      }
      return FirmwarePackage(
        profile: m['profile'] as String,
        chip: chip,
        version: m['version'] as String,
        images: images,
      );
    } on FirmwarePackageRefused {
      rethrow;
    } on Object catch (e) {
      throw FirmwarePackageRefused(FirmwarePackageProblem.unreadable, '$e');
    }
  }

  /// The board model the images are built for (the firmware's profile name).
  final String profile;
  final EspChip chip;
  final String version;
  final List<FirmwarePackageImage> images;

  /// The images ready for [EspRomLoader.flash], once the package is found to be for [boardProfile] on [boardChip] and
  /// every downloaded file in [files] (by its name) has the length and SHA-256 the package says.
  List<EspImage> imagesFor({
    required String boardProfile,
    required EspChip boardChip,
    required Map<String, Uint8List> files,
  }) {
    if (boardProfile != profile) throw FirmwarePackageRefused(FirmwarePackageProblem.otherBoard, profile);
    if (boardChip != chip) throw FirmwarePackageRefused(FirmwarePackageProblem.otherChip, boardChip.name);
    return [for (final i in images) (offset: i.offset, bytes: _checked(i, files[i.file]))];
  }

  static Uint8List _checked(FirmwarePackageImage image, Uint8List? bytes) {
    if (bytes == null || bytes.length != image.size || sha256.convert(bytes).toString() != image.sha256) {
      throw FirmwarePackageRefused(FirmwarePackageProblem.imageChanged, image.file);
    }
    return bytes;
  }
}
