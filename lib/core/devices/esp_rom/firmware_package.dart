// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board's first install as CI packages it (firmware/till/tools/package_install.py): install.json names the
// board profile, the chip, the version and every image with where it goes, its length and its SHA-256. The app reads it,
// refuses a package for another board or chip, and checks each image's SHA-256 before a byte is written: a download that
// is not what was built never reaches the board.
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../../failure/app_failure.dart' show TypedRefusal;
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

  /// An image the package names was not given with it.
  imageMissing,

  /// Two of the files picked have one name, so which is meant is unknown.
  duplicateName,
}

class FirmwarePackageRefused implements TypedRefusal {
  const FirmwarePackageRefused(this.problem, [this.detail = '']);

  final FirmwarePackageProblem problem;
  final String detail;

  @override
  String toString() => 'FirmwarePackageRefused: ${problem.name} $detail';
}

/// #4466 -- a package as picked: the package and its images by file name, ready for an install.
typedef FirmwarePackageFiles = ({FirmwarePackage package, Map<String, Uint8List> files});

/// One image the package names.
typedef FirmwarePackageImage = ({int offset, String file, int size, String sha256});

/// A board's first install, read from its install.json (data/firmware_package_json.dart).
class FirmwarePackage {
  const FirmwarePackage({required this.profile, required this.chip, required this.version, required this.images});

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
