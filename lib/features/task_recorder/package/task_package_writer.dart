// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1872 — writing a task package: the manifest lists every other file with its size and SHA-256, the recording is
// the canonical plain-JSON export, and the same recording always packs to the same bytes. #4746 -- apart from
// the reader (task_package.dart).
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo_task_recording/task_recording.dart';

import '../domain/task_recording_codec.dart';
import 'storyboard_review.dart';
import 'task_package_format.dart';

/// Builds a package. [transcript] is the readable text the caller made
/// in the person's language; [claims] are informative only.
Uint8List writeTaskPackage(
  TaskRecording recording, {
  String? transcript,
  List<TaskPackageAsset> assets = const [],
  Map<String, String> claims = const {},
  StoryboardReview? storyboard,
}) {
  final storyboardBytes = storyboard == null
      ? null
      : utf8.encode(storyboard.toText());
  final recordingBytes = utf8.encode('${encodeRecordingText(recording)}\n');
  final transcriptBytes = transcript == null ? null : utf8.encode(transcript);
  for (final a in assets) {
    if (!taskPackageMediaPath.hasMatch(a.path)) {
      throw ArgumentError.value(a.path, 'assets', 'not a package media path');
    }
  }
  Map<String, Object?> entry(String path, List<int> bytes) => {
    'path': path,
    'sha256': taskPackageSha256(bytes),
    'bytes': bytes.length,
  };
  final manifest = {
    'format': taskPackageFormat,
    'package_version': storyboardBytes == null ? 1 : taskPackageVersion,
    'product': 'deskilo',
    'recording': {
      ...entry(taskPackageRecordingPath, recordingBytes),
      'schema_version': schemaVersionOf(recording),
      'action_contract_version': recording.actionContractVersion,
      'kind': recording.kind.wire,
      'completeness': recording.completeness.wire,
    },
    if (transcriptBytes != null)
      'transcript': entry(taskPackageTranscriptPath, transcriptBytes),
    if (storyboardBytes != null)
      'storyboard': entry(taskPackageStoryboardPath, storyboardBytes),
    'assets': [
      for (final a in assets)
        {...entry(a.path, a.bytes), 'media_type': a.mediaType},
    ],
    'claims': {for (final c in claims.entries) c.key: c.value},
  };
  final archive = Archive();
  void add(String name, List<int> bytes) {
    final file = ArchiveFile.bytes(name, bytes)
      // A fixed time: the same recording always packs to the same bytes.
      ..lastModTime = 0x21000000;
    archive.add(file);
  }

  add(
    taskPackageManifestPath,
    utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest)),
  );
  add(taskPackageRecordingPath, recordingBytes);
  if (transcriptBytes != null) add(taskPackageTranscriptPath, transcriptBytes);
  if (storyboardBytes != null) add(taskPackageStoryboardPath, storyboardBytes);
  for (final a in assets) {
    add(a.path, a.bytes);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
