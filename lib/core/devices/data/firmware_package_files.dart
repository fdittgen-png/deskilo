// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a package as the person picks it: install.json and the images it names, by their file names. Read and checked
// as soon as it is picked, so a missing image or an unreadable install.json is said before a board is touched.
import 'dart:convert';
import 'dart:typed_data';

import '../esp_rom/firmware_package.dart';
import 'firmware_package_json.dart';

/// The package and its images by file name, ready for an install.
typedef FirmwarePackageFiles = ({FirmwarePackage package, Map<String, Uint8List> files});

/// The name of the file that describes a package.
const _index = 'install.json';

/// Reads [picked] (each file's bytes by its name). Throws [FirmwarePackageRefused]: unreadable without a readable
/// install.json, imageMissing when an image it names is not among [picked].
FirmwarePackageFiles readFirmwarePackageFiles(Map<String, Uint8List> picked) {
  final index = picked[_index];
  if (index == null) throw const FirmwarePackageRefused(FirmwarePackageProblem.unreadable, _index);
  final String text;
  try {
    text = utf8.decode(index);
  } on FormatException catch (e, st) {
    Error.throwWithStackTrace(FirmwarePackageRefused(FirmwarePackageProblem.unreadable, e.message), st);
  }
  final package = readFirmwarePackage(text);
  for (final image in package.images) {
    if (!picked.containsKey(image.file)) throw FirmwarePackageRefused(FirmwarePackageProblem.imageMissing, image.file);
  }
  return (package: package, files: {for (final i in package.images) i.file: picked[i.file]!});
}
