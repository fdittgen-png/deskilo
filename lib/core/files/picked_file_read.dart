// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A file a person picks or drops is read here, the same way for both: its
// size is asked first and a file over the limit is refused before a byte is
// read; a file the device does not hand over, or one that is not UTF-8 text
// where text is expected, is refused with its reason. A refusal changes
// nothing: the caller says it and stops.
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../trace/trace_logger.dart';
import '../ui/app_snack.dart';

/// Why a picked or dropped file was not read.
enum FileReadRefusal {
  /// Larger than the limit of its kind; not read at all.
  tooLarge,

  /// The browser or the device did not hand the bytes over.
  unreadable,

  /// Read, but not UTF-8 text where text is expected.
  notText,
}

/// A file read, or the reason it was not.
sealed class FileRead<T> {
  const FileRead();
}

/// The file's content.
final class FileReadOk<T> extends FileRead<T> {
  const FileReadOk(this.value);
  final T value;
}

/// The file was refused; nothing of it is used.
final class FileReadRefused<T> extends FileRead<T> {
  const FileReadRefused(this.reason);
  final FileReadRefusal reason;
}

/// The bytes of [file]. Its size is checked against [maxBytes] before it is
/// read; null means the kind of file has no limit configured yet, and the
/// call stays counted by test/lint/picked_file_read_test.dart until it has.
Future<FileRead<Uint8List>> readPickedBytes(
  XFile file, {
  required int? maxBytes,
}) async {
  try {
    if (maxBytes != null && await file.length() > maxBytes) {
      return const FileReadRefused(FileReadRefusal.tooLarge);
    }
    return FileReadOk(await file.readAsBytes());
  } on Object catch (e, st) {
    TraceLogger.instance
        .warn('files', 'a picked file could not be read', error: e, stackTrace: st);
    return const FileReadRefused(FileReadRefusal.unreadable);
  }
}

/// The UTF-8 text of [file], read as [readPickedBytes] reads it. Decoded
/// explicitly: `XFile.readAsString` is not UTF-8-safe for data-backed files.
Future<FileRead<String>> readPickedText(
  XFile file, {
  required int? maxBytes,
}) async {
  switch (await readPickedBytes(file, maxBytes: maxBytes)) {
    case FileReadRefused(:final reason):
      return FileReadRefused(reason);
    case FileReadOk(:final value):
      return pickedTextOf(value);
  }
}

/// The UTF-8 text the [bytes] of a picked file are, for a place that takes text and other files and looks at the bytes
/// first.
FileRead<String> pickedTextOf(Uint8List bytes) {
  try {
    return FileReadOk(utf8.decode(bytes));
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.info, 'files', 'a picked file is not UTF-8 text', error: e, stackTrace: st);
    return const FileReadRefused(FileReadRefusal.notText);
  }
}

/// The sentence a refusal is said with.
@visibleForTesting
String fileReadRefusalText(AppLocalizations l10n, FileReadRefusal reason) =>
    switch (reason) {
      FileReadRefusal.tooLarge => l10n.fileReadRefusedTooLarge,
      FileReadRefusal.unreadable => l10n.fileReadRefusedUnreadable,
      FileReadRefusal.notText => l10n.fileReadRefusedNotText,
    };

/// The content [read] answers, or null once its refusal was said on the
/// page (or the page is gone).
Future<T?> contentOrSay<T>(
  BuildContext context,
  Future<FileRead<T>> read,
) async {
  final result = await read;
  if (!context.mounted) return null;
  switch (result) {
    case FileReadOk(:final value):
      return value;
    case FileReadRefused(:final reason):
      AppSnack.error(context, fileReadRefusalText(context.l10n, reason));
      return null;
  }
}
