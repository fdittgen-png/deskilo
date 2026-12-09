// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1872 — the portable task package: `<name>.deskilo-task.zip`.
//
// ## What is inside
//
//   manifest.json    format, package version, what the recording is
//                    (schema, contract, source or edited, completeness),
//                    and the size and SHA-256 of every other file
//   recording.json   the canonical recording (task_recording_codec.dart)
//   transcript.md    optional: the steps as readable text
//   media/<name>     optional: approved images, video, captions
//
// The recording inside IS the plain-JSON export; the package adds an
// inventory, a transcript and media, never a second format. A checksum
// says a file is the one the manifest listed — not who made it, not that
// it is true, not that anybody may use it. `claims` keep what the maker
// said about the package (a title, "reviewed") as claims: they grant
// nothing, and every import is an untrusted private draft.
//
// ## What reading refuses (OWASP file-upload rules, fail closed)
//
// Too large before parsing; not a zip; more entries than allowed; any
// path outside the fixed allow-list (so no traversal, absolute, drive or
// UNC path, no backslash, no upper case, no Unicode look-alike, no
// nested archive, no script); a duplicate entry; a symbolic link; an
// encrypted entry; a compression other than stored or deflate; an entry
// whose inflated bytes pass its cap — counted WHILE inflating, so a
// forged size or a zip bomb stops at the cap, never in memory; inflated
// bytes that differ from the declared size; a file the manifest does not
// list, or a listed file that is missing or whose checksum differs; and
// a recording the canonical validator refuses. Error details are fixed
// codes, never an imported name or text.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo_task_recording/task_recording.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/task_recording_codec.dart';
import 'storyboard_review.dart';
import 'task_package_format.dart';
import 'task_package_inflate.dart';

export 'task_package_format.dart'
    show TaskPackage, TaskPackageAsset, TaskPackageIssueCode, TaskPackageLimits, TaskPackageReadResult, taskPackageExtension;
export 'task_package_writer.dart' show writeTaskPackage;

/// Reads and validates [bytes] as a package.
TaskPackageReadResult readTaskPackage(
  Uint8List bytes, {
  TaskPackageLimits limits = const TaskPackageLimits(),
  RecordingLimits recordingLimits = const RecordingLimits(),
}) {
  TaskPackageReadResult refuse(TaskPackageIssueCode code) =>
      TaskPackageReadResult(null, [code]);

  if (bytes.length > limits.maxPackageBytes) {
    return refuse(TaskPackageIssueCode.tooLarge);
  }
  final ZipDirectory directory;
  try {
    directory = ZipDirectory()..read(InputMemoryStream(bytes));
  } on Object catch (e, st) {
    // A malformed archive is a refusal; only the error's type is traced,
    // never its message, which may quote the untrusted file.
    TraceLogger.instance.warn(
      'recorder',
      'package refused: not a zip (${e.runtimeType})',
      stackTrace: st,
    );
    return refuse(TaskPackageIssueCode.notAZip);
  }
  final headers = directory.fileHeaders;
  if (headers.isEmpty) return refuse(TaskPackageIssueCode.notAZip);
  if (headers.length > limits.maxEntries) {
    return refuse(TaskPackageIssueCode.tooManyEntries);
  }

  final files = <String, Uint8List>{};
  var expanded = 0;
  for (final header in headers) {
    final name = header.filename;
    final pathIssue = taskPackagePathIssue(name);
    if (pathIssue != null) return refuse(pathIssue);
    if (files.containsKey(name)) {
      return refuse(TaskPackageIssueCode.duplicateEntry);
    }
    final fileType = (header.externalFileAttributes >> 16) & 0xf000;
    if (fileType == 0xa000) return refuse(TaskPackageIssueCode.symbolicLink);
    if (header.generalPurposeBitFlag & 0x1 != 0) {
      return refuse(TaskPackageIssueCode.encrypted);
    }
    final method = header.compressionMethod;
    if (method != ZipFile.zipCompressionStore &&
        method != ZipFile.zipCompressionDeflate) {
      return refuse(TaskPackageIssueCode.unsupportedCompression);
    }
    final zf = header.file;
    if (zf == null || zf.filename != name) {
      return refuse(TaskPackageIssueCode.notAZip);
    }
    final cap = name.startsWith('media/')
        ? limits.maxMediaBytes
        : limits.maxTextBytes;
    if (header.uncompressedSize > cap) {
      return refuse(TaskPackageIssueCode.entryTooLarge);
    }
    final Uint8List content;
    try {
      content = inflateCapped(
        zf.getRawContent(),
        method,
        cap: cap,
        remaining: limits.maxExpandedBytes - expanded,
      );
    } on CapExceeded catch (e, st) {
      TraceLogger.instance.warn(
        'recorder',
        'package refused: entry over its cap',
        stackTrace: st,
      );
      return refuse(
        e.total
            ? TaskPackageIssueCode.expandedTooLarge
            : TaskPackageIssueCode.entryTooLarge,
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'recorder',
        'package refused: bad entry (${e.runtimeType})',
        stackTrace: st,
      );
      return refuse(TaskPackageIssueCode.notAZip);
    }
    if (content.length != header.uncompressedSize) {
      return refuse(TaskPackageIssueCode.sizeMismatch);
    }
    expanded += content.length;
    files[name] = content;
  }
  return _readManifest(files, limits, recordingLimits);
}

TaskPackageReadResult _readManifest(
  Map<String, Uint8List> files,
  TaskPackageLimits limits,
  RecordingLimits recordingLimits,
) {
  try {
    return _ManifestReader(files, limits, recordingLimits).read();
  } on _Refused catch (r, st) {
    TraceLogger.instance.warn(
      'recorder',
      'package refused: ${r.code.name}',
      stackTrace: st,
    );
    return TaskPackageReadResult(null, [r.code]);
  }
}

/// A check of the manifest failed: the whole package is refused with [code].
class _Refused implements Exception {
  const _Refused(this.code);
  final TaskPackageIssueCode code;
}

/// Reads one package's manifest: each section is checked by its own
/// method, the first failure refuses the package.
class _ManifestReader {
  _ManifestReader(this.files, this.limits, this.recordingLimits);

  final Map<String, Uint8List> files;
  final TaskPackageLimits limits;
  final RecordingLimits recordingLimits;
  final Set<String> listed = {taskPackageManifestPath};
  late final int version;

  static const _rootKeys = {
    'format',
    'package_version',
    'product',
    'recording',
    'transcript',
    'storyboard',
    'assets',
    'claims',
  };

  TaskPackageReadResult read() {
    final json = _root();
    final recordingEntry = json['recording'];
    _check(recordingEntry, const {
      'schema_version',
      'action_contract_version',
      'kind',
      'completeness',
    }, path: taskPackageRecordingPath);
    final transcript = _transcript(json);
    final storyboard = _storyboard(json);
    final assets = _assets(json['assets']);
    if (files.keys.any((name) => !listed.contains(name))) {
      throw const _Refused(TaskPackageIssueCode.unlistedFile);
    }
    final claims = _claims(json['claims']);

    final decoded = decodeRecordingText(
      _text(taskPackageRecordingPath),
      limits: recordingLimits,
    );
    if (!decoded.accepted) {
      return TaskPackageReadResult(null, const [
        TaskPackageIssueCode.badRecording,
      ], recordingIssues: decoded.issues);
    }
    final recording = decoded.recording!;
    final summary = recordingEntry as Map;
    if (summary['schema_version'] != schemaVersionOf(recording) ||
        summary['action_contract_version'] != recording.actionContractVersion ||
        summary['kind'] != recording.kind.wire ||
        summary['completeness'] != recording.completeness.wire) {
      throw const _Refused(TaskPackageIssueCode.inconsistent);
    }
    return TaskPackageReadResult(
      TaskPackage(
        recording: recording,
        runnable: decoded.runnable,
        transcript: transcript,
        assets: assets,
        claims: claims,
        storyboard: storyboard,
      ),
      const [],
      recordingIssues: decoded.issues,
    );
  }

  /// The manifest object, its format and its version.
  Map<Object?, Object?> _root() {
    final raw = files[taskPackageManifestPath];
    if (raw == null) throw const _Refused(TaskPackageIssueCode.missingManifest);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(raw));
    } on FormatException {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    if (json is! Map ||
        !json.keys.every(_rootKeys.contains) ||
        json['format'] != taskPackageFormat) {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    final v = json['package_version'];
    if (v is! int || v < 1 || v > taskPackageVersion) {
      throw const _Refused(TaskPackageIssueCode.unsupportedVersion);
    }
    version = v;
    return json;
  }

  /// Checks one listed file: present, the declared size, the checksum.
  void _check(
    Object? entry,
    Set<String> extraKeys, {
    String? path,
    bool media = false,
  }) {
    if (entry is! Map) throw const _Refused(TaskPackageIssueCode.badManifest);
    const keys = {'path', 'sha256', 'bytes'};
    if (!entry.keys.every((k) => keys.contains(k) || extraKeys.contains(k))) {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    final p = entry['path'];
    if (p is! String ||
        (path != null && p != path) ||
        (media && !taskPackageMediaPath.hasMatch(p))) {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    if (!listed.add(p)) {
      throw const _Refused(TaskPackageIssueCode.duplicateEntry);
    }
    final content = files[p];
    if (content == null) throw const _Refused(TaskPackageIssueCode.missingFile);
    if (entry['bytes'] != content.length ||
        entry['sha256'] != taskPackageSha256(content)) {
      throw const _Refused(TaskPackageIssueCode.checksumMismatch);
    }
  }

  String _text(String path) {
    try {
      return utf8.decode(files[path]!);
    } on FormatException {
      throw const _Refused(TaskPackageIssueCode.badText);
    }
  }

  String? _transcript(Map<Object?, Object?> json) {
    if (json['transcript'] == null) return null;
    _check(json['transcript'], const {}, path: taskPackageTranscriptPath);
    return _text(taskPackageTranscriptPath);
  }

  StoryboardReview? _storyboard(Map<Object?, Object?> json) {
    if (json['storyboard'] == null) return null;
    // A storyboard needs version 2; a version-1 package never has one.
    if (version < 2) throw const _Refused(TaskPackageIssueCode.badManifest);
    _check(json['storyboard'], const {}, path: taskPackageStoryboardPath);
    return StoryboardReview.parse(_text(taskPackageStoryboardPath)) ??
        (throw const _Refused(TaskPackageIssueCode.badManifest));
  }

  List<TaskPackageAsset> _assets(Object? assetList) {
    if (assetList != null && assetList is! List) {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    final assets = <TaskPackageAsset>[];
    for (final a in (assetList as List?) ?? const <Object?>[]) {
      _check(a, const {'media_type'}, media: true);
      final asset = TaskPackageAsset(
        (a as Map)['path'] as String,
        files[a['path']]!,
      );
      if (a['media_type'] != asset.mediaType) {
        throw const _Refused(TaskPackageIssueCode.badManifest);
      }
      assets.add(asset);
    }
    return assets;
  }

  Map<String, String> _claims(Object? raw) {
    final claimsRaw = raw ?? const <String, Object?>{};
    if (claimsRaw is! Map || claimsRaw.length > limits.maxClaims) {
      throw const _Refused(TaskPackageIssueCode.badManifest);
    }
    final claims = <String, String>{};
    for (final c in claimsRaw.entries) {
      final k = c.key;
      final v = c.value;
      if (k is! String ||
          v is! String ||
          !RegExp(r'^[a-z][a-z0-9_]{0,31}$').hasMatch(k) ||
          v.length > limits.maxClaimLength ||
          v.runes.any((r) => r < 0x20 || r == 0x7f)) {
        throw const _Refused(TaskPackageIssueCode.badManifest);
      }
      claims[k] = v;
    }
    return claims;
  }
}
