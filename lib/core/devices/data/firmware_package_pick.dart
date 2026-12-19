// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files a person picks as a board package, read only as far as the
// package needs them: two files of one name are refused before anything is
// read; install.json is read; every image it names is checked for the length
// it declares, all of them before any image is read; a file it does not
// name is never read. What comes out goes to readFirmwarePackageFiles,
// which keeps its own checks.
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' show XFile;

import '../../files/picked_file_read.dart';
import '../esp_rom/firmware_package.dart';
import 'firmware_package_json.dart';

/// The name of the file that describes a package.
const _index = 'install.json';

/// Reads [picked] as a package: each needed file's bytes by its name.
/// Throws [FirmwarePackageRefused].
Future<Map<String, Uint8List>> readPickedPackage(List<XFile> picked) async {
  final byName = <String, XFile>{};
  for (final file in picked) {
    if (byName.containsKey(file.name)) {
      throw FirmwarePackageRefused(
          FirmwarePackageProblem.duplicateName, file.name);
    }
    byName[file.name] = file;
  }
  final indexFile = byName[_index];
  if (indexFile == null) {
    throw const FirmwarePackageRefused(FirmwarePackageProblem.unreadable, _index);
  }
  // No size limit is configured for install.json; the image limits are the
  // lengths it declares.
  final index = await _bytes(indexFile, maxBytes: null);
  final String text;
  try {
    text = utf8.decode(index);
  } on FormatException catch (e, st) {
    Error.throwWithStackTrace(
        FirmwarePackageRefused(FirmwarePackageProblem.unreadable, e.message),
        st);
  }
  final package = readFirmwarePackage(text);
  final named = [
    for (final image in package.images)
      if (byName[image.file] case final file?) (image: image, file: file),
  ];
  for (final (:image, :file) in named) {
    if (await _length(file) != image.size) {
      throw FirmwarePackageRefused(
          FirmwarePackageProblem.imageChanged, image.file);
    }
  }
  return {
    _index: index,
    for (final (:image, :file) in named)
      image.file: await _bytes(file, maxBytes: image.size),
  };
}

Future<int> _length(XFile file) async {
  try {
    return await file.length();
  } on Object catch (e, st) {
    Error.throwWithStackTrace(
        FirmwarePackageRefused(FirmwarePackageProblem.unreadable, file.name),
        st);
  }
}

Future<Uint8List> _bytes(XFile file, {required int? maxBytes}) async =>
    switch (await readPickedBytes(file, maxBytes: maxBytes)) {
      FileReadOk(:final value) => value,
      FileReadRefused(reason: FileReadRefusal.tooLarge) =>
        throw FirmwarePackageRefused(
            FirmwarePackageProblem.imageChanged, file.name),
      FileReadRefused() => throw FirmwarePackageRefused(
          FirmwarePackageProblem.unreadable, file.name),
    };
