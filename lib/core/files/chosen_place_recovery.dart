// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5146 — what a direct write over a file the person chose to replace keeps
// aside first, and how it gives the earlier bytes back when the write fails.
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../failure/app_failure.dart';
import '../ids/request_id.dart';
import '../trace/trace_logger.dart';

/// The steps around a direct write that replaces a file: [existing] reads
/// what is there (null when nothing), [keep] copies it to a recovery file in
/// the app's own folder before a byte is written, [restore] writes it back
/// after a failed write. A test supplies its own.
class ChosenPlaceRecovery {
  const ChosenPlaceRecovery({
    this.existing = _existingBytes,
    this.keep = _keepRecovery,
    this.restore = _writeBack,
  });

  final Future<List<int>?> Function(File target) existing;
  final Future<File> Function(File target, List<int> before) keep;
  final Future<void> Function(File target, List<int> before) restore;

  /// After a failed direct write over [target]: [before] is written back.
  /// When it cannot be, [ReplacedFileNotRestored] names the copy [kept],
  /// which stays; otherwise the caller removes the copy.
  Future<void> giveBack(File target, List<int> before, File kept) async {
    try {
      await restore(target, before);
    } on Object catch (e, st) {
      TraceLogger.instance.error('files', 'replaced file not given back',
          error: e, stackTrace: st);
      Error.throwWithStackTrace(ReplacedFileNotRestored(kept.path), st);
    }
    TraceLogger.instance.warn('files', 'replaced file given back');
  }
}

/// A failed direct write whose target held a file the person chose to
/// replace, and that file could not be written back: its earlier content is
/// at [recoveryPath], in the app's own folder.
class ReplacedFileNotRestored implements TypedRefusal {
  const ReplacedFileNotRestored(this.recoveryPath);

  final String recoveryPath;

  @override
  String toString() => 'ReplacedFileNotRestored($recoveryPath)';
}

/// The bytes of the file at [target], or null when there is none; a file
/// that is there and cannot be read throws.
Future<List<int>?> _existingBytes(File target) async =>
    target.existsSync() ? await target.readAsBytes() : null;

/// Copies [before] to a file of its own in the app's support folder, under
/// [target]'s name, and answers it.
Future<File> _keepRecovery(File target, List<int> before) async {
  final folder = Directory(
    '${(await getApplicationSupportDirectory()).path}/recovered/${newRequestId()}',
  );
  await folder.create(recursive: true);
  final name = target.uri.pathSegments.last;
  final copy = File('${folder.path}/$name');
  await copy.writeAsBytes(before, flush: true);
  return copy;
}

Future<void> _writeBack(File target, List<int> before) =>
    target.writeAsBytes(before, flush: true);
