// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from a file on the person's device to lines the app can hand over. Nothing is sent here.
import 'package:file_selector/file_selector.dart' show XFile, XTypeGroup;

import '../../../core/files/picked_file_read.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/read_take_on_file.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_words.dart';

/// What the choice of a file offers and what a card takes when a file is dropped on it. An old .xls is among them: the
/// app does not read it, but says so and what to do, which a greyed out file in the picker does not.
const takeOnFileTypes = XTypeGroup(
  extensions: ['xlsx', 'csv', 'txt', 'tsv', 'xlsm', 'xls'],
  mimeTypes: [
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-excel.sheet.macroEnabled.12',
    'application/vnd.ms-excel',
    'text/csv',
    // what Android calls a .csv
    'text/comma-separated-values',
    'text/tab-separated-values',
    'text/plain',
  ],
  uniformTypeIdentifiers: [
    'org.openxmlformats.spreadsheetml.sheet',
    'org.openxmlformats.spreadsheetml.sheet.macroenabled',
    'com.microsoft.excel.xls',
    'public.comma-separated-values-text',
    'public.tab-separated-values-text',
    'public.plain-text',
  ],
);

/// A file a person chose, by its [name], and what became of reading it.
sealed class TakeOnChoice {
  const TakeOnChoice(this.name);

  /// The name of the file.
  final String name;
}

/// The file was read.
class TakeOnChoiceRead extends TakeOnChoice {
  /// The choice of [file].
  TakeOnChoiceRead(this.file) : super(file.name);

  /// The lines, and what a person should hear about them.
  final TakeOnFile file;
}

/// The file cannot be read.
class TakeOnChoiceRefused extends TakeOnChoice {
  /// The choice of the file [name] with its [problem].
  const TakeOnChoiceRefused(super.name, this.problem);

  /// What is wrong with it.
  final TakeOnProblem problem;
}

/// The device or the browser did not hand the file over: nothing is known about what is in it.
class TakeOnChoiceUnreadable extends TakeOnChoice {
  /// The choice of the file [name].
  const TakeOnChoiceUnreadable(super.name);
}

/// Reads a file a person picked or dropped, without sending anything.
class TakeOnChooser {
  /// A chooser that reads at most [_maxBytes] of a file.
  const TakeOnChooser(this._maxBytes);

  final int _maxBytes;

  /// Reads [file], picked or dropped, as lines of [kind] in the [words] of the person.
  Future<TakeOnChoice> read(XFile file, TakeOnKind kind, TakeOnWords words) async {
    switch (await readPickedBytes(file, maxBytes: _maxBytes)) {
      case FileReadRefused(reason: FileReadRefusal.tooLarge):
        return TakeOnChoiceRefused(file.name, const TakeOnTooLarge());
      case FileReadRefused():
        return TakeOnChoiceUnreadable(file.name);
      case FileReadOk(:final value):
        try {
          return TakeOnChoiceRead(readTakeOnFile(kind, file.name, value, words));
        } on TakeOnProblem catch (problem, stack) {
          TraceLogger.instance.log(
            TraceLevel.info,
            'take_on',
            'a chosen file cannot be read',
            error: problem,
            stackTrace: stack,
          );
          return TakeOnChoiceRefused(file.name, problem);
        }
    }
  }
}
