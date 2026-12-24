// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the report sheet offers: the document to look at, and its file.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prepared_letter.dart';

/// The one thing a caller hands to the report sheet.
class SheetDocument {
  /// A document whose [file] is not a letter's, or that is prepared only once
  /// a person chose what to do with it.
  const SheetDocument({required this.file, this.view});

  /// The [letter] itself: seen and printed from the same preparation, its file
  /// under [fileName] or else its title.
  SheetDocument.letter(WidgetRef ref, PreparedLetter letter, {String? fileName})
    : view = (() => letter),
      file = (() => preparedLetterPdf(ref, letter, fileName: fileName));

  /// What the quick view shows: null when there is nothing to show any more.
  /// Without it the sheet offers to save and to share only.
  final PreparedLetter? Function()? view;

  /// Makes the file.
  final Future<({Uint8List bytes, String fileName})> Function() file;
}
