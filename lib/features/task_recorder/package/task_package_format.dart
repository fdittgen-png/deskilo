// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1872 — the task package's fixed format: its name and version, the files it may hold (manifest, recording,
// transcript, storyboard, media by an allow-list), what a package and a read of one are, and the path rule that
// refuses anything outside the allow-list. #4746 -- apart from the writer and the reader (task_package.dart).
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:deskilo_task_recording/task_recording.dart';
import 'package:deskilo_task_recording/task_recording_codec.dart' show RecordingIssue;

import 'storyboard_review.dart';

const String taskPackageFormat = 'deskilo.task-package';

/// The newest package version this build writes and reads. Version 2
/// (#1876) adds the optional reviewed storyboard; a package without one
/// is still written as version 1, so older readers keep reading it.
const int taskPackageVersion = 2;
const String taskPackageExtension = '.deskilo-task.zip';

const String taskPackageManifestPath = 'manifest.json';
const String taskPackageRecordingPath = 'recording.json';
const String taskPackageTranscriptPath = 'transcript.md';
const String taskPackageStoryboardPath = 'storyboard.json';

/// The media a package may carry, by extension.
const Map<String, String> _taskPackageMediaTypes = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'mp4': 'video/mp4',
  'webm': 'video/webm',
  'vtt': 'text/vtt',
};

final RegExp taskPackageMediaPath = RegExp(
  r'^media/[a-z0-9][a-z0-9_-]{0,60}\.(png|jpg|jpeg|webp|mp4|webm|vtt)$',
);

/// The bounds a package is read within.
class TaskPackageLimits {
  const TaskPackageLimits({
    this.maxPackageBytes = 64 * 1024 * 1024,
    this.maxEntries = 64,
    this.maxTextBytes = 1024 * 1024,
    this.maxMediaBytes = 48 * 1024 * 1024,
    this.maxExpandedBytes = 96 * 1024 * 1024,
    this.maxClaims = 8,
    this.maxClaimLength = 200,
  });

  final int maxPackageBytes;
  final int maxEntries;

  /// manifest, recording and transcript, each.
  final int maxTextBytes;

  /// One media file.
  final int maxMediaBytes;

  /// Everything inflated together.
  final int maxExpandedBytes;
  final int maxClaims;
  final int maxClaimLength;
}

/// One media file in a package.
class TaskPackageAsset {
  const TaskPackageAsset(this.path, this.bytes);

  /// `media/<name>.<ext>`, from the allow-list.
  final String path;
  final Uint8List bytes;

  String get mediaType =>
      _taskPackageMediaTypes[path.substring(path.lastIndexOf('.') + 1)]!;
}

/// A package read back. Always an untrusted private draft.
class TaskPackage {
  const TaskPackage({
    required this.recording,
    required this.runnable,
    this.transcript,
    this.assets = const [],
    this.claims = const {},
    this.storyboard,
  });

  final TaskRecording recording;

  /// #1876 — what the maker decided about the storyboard, if they kept
  /// one: replayed on a storyboard derived again (storyboard_review.dart).
  final StoryboardReview? storyboard;

  /// False when a step names an action this build does not know: a
  /// transcript may be shown, a guide may not run.
  final bool runnable;
  final String? transcript;
  final List<TaskPackageAsset> assets;

  /// What the maker said, kept as claims. Grants nothing.
  final Map<String, String> claims;
}

enum TaskPackageIssueCode {
  tooLarge,
  notAZip,
  tooManyEntries,
  unsafePath,
  unexpectedEntry,
  duplicateEntry,
  symbolicLink,
  encrypted,
  unsupportedCompression,
  entryTooLarge,
  expandedTooLarge,
  sizeMismatch,
  missingManifest,
  badManifest,
  unsupportedVersion,
  missingFile,
  unlistedFile,
  checksumMismatch,
  badText,
  badRecording,
  inconsistent,
}

/// What reading a package produced.
class TaskPackageReadResult {
  const TaskPackageReadResult(
    this.package,
    this.issues, {
    this.recordingIssues = const [],
  });

  final TaskPackage? package;
  final List<TaskPackageIssueCode> issues;

  /// The canonical validator's findings on recording.json.
  final List<RecordingIssue> recordingIssues;

  bool get accepted => package != null;
}

String taskPackageSha256(List<int> bytes) => sha256.convert(bytes).toString();

/// What an entry's [name] is refused for, or null when the allow-list holds it: a traversal, an absolute, drive or
/// UNC path, a backslash or a control character is unsafe; any other name outside the list is unexpected.
TaskPackageIssueCode? taskPackagePathIssue(String name) {
  if (name == taskPackageManifestPath ||
      name == taskPackageRecordingPath ||
      name == taskPackageTranscriptPath ||
      name == taskPackageStoryboardPath ||
      taskPackageMediaPath.hasMatch(name)) {
    return null;
  }
  final unsafe =
      name.isEmpty ||
      name.startsWith('/') ||
      name.contains('\\') ||
      name.contains(':') ||
      name.split('/').any((s) => s == '..' || s == '.' || s.isEmpty) ||
      name.runes.any((r) => r < 0x20 || r == 0x7f);
  return unsafe
      ? TaskPackageIssueCode.unsafePath
      : TaskPackageIssueCode.unexpectedEntry;
}
