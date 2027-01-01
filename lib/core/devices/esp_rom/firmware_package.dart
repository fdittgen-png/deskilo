// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board's first install as CI packages it (firmware/till/tools/package_install.py): install.json names the
// board profile, the chip, the version and every image with where it goes, its length and its SHA-256. The app reads it,
// refuses a package for another board or chip, and checks each image's SHA-256 before a byte is written: a download that
// is not what was built never reaches the board.
// #5257 -- it also carries the flash it was built for (size and mode) and the ESP-IDF that built it, and the images are
// read before a write: each program begins as a program does, and the partition table is one this flash can hold, with a
// place for each program the package writes.
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../../failure/app_failure.dart' show TypedRefusal;
import 'esp_rom_loader.dart';
import 'partition_table.dart';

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

  /// #5257 -- a program of the package does not begin as one: the board would not start it.
  badHeader,

  /// #5257 -- the package's partition table is none, or does not hold on its flash.
  badPartitionTable,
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

/// #5257 -- the byte every program for these chips begins with.
const _programMagic = 0xe9;

/// One image the package names.
typedef FirmwarePackageImage = ({int offset, String file, int size, String sha256});

/// A board's first install, read from its install.json (data/firmware_package_json.dart).
class FirmwarePackage {
  const FirmwarePackage({
    required this.profile,
    required this.chip,
    required this.version,
    required this.flashSize,
    required this.flashMode,
    required this.idfVersion,
    required this.images,
  });

  /// The board model the images are built for (the firmware's profile name).
  final String profile;
  final EspChip chip;
  final String version;

  /// #5257 -- the flash it was built for: its size in bytes, and the mode it is read in.
  final int flashSize;
  final String flashMode;

  /// #5257 -- the version of ESP-IDF that built it.
  final String idfVersion;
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
    final ready = [for (final i in images) (offset: i.offset, bytes: _checked(i, files[i.file]))];
    final table = _tableOf(ready);
    for (final (i, image) in ready.indexed) {
      // before the table there is only the bootloader; after it, what lies where a program goes
      final program = image.offset < partitionTableOffset || table.programAt(image.offset) != null;
      if (program && (image.bytes.isEmpty || image.bytes.first != _programMagic)) {
        throw FirmwarePackageRefused(FirmwarePackageProblem.badHeader, images[i].file);
      }
    }
    return ready;
  }

  /// #5257 -- the partition table [files] hold for this package. Throws [FirmwarePackageRefused] as [imagesFor] does.
  PartitionTable tableIn(Map<String, Uint8List> files) =>
      _tableOf([for (final i in images) (offset: i.offset, bytes: _checked(i, files[i.file]))]);

  PartitionTable _tableOf(List<EspImage> ready) {
    final image = ready.where((i) => i.offset == partitionTableOffset).firstOrNull;
    final table = image == null ? null : PartitionTable.read(image.bytes);
    final runsOver = table != null &&
        ready.any((i) => switch (table.programAt(i.offset)) {
          final part? => i.bytes.length > part.size,
          null => false,
        });
    if (table == null || !table.fits(flashSize) || runsOver) {
      throw const FirmwarePackageRefused(FirmwarePackageProblem.badPartitionTable);
    }
    return table;
  }

  static Uint8List _checked(FirmwarePackageImage image, Uint8List? bytes) {
    if (bytes == null || bytes.length != image.size || sha256.convert(bytes).toString() != image.sha256) {
      throw FirmwarePackageRefused(FirmwarePackageProblem.imageChanged, image.file);
    }
    return bytes;
  }
}
