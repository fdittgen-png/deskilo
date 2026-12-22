// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seller's address is built in one place (`sellerAddressOf`): the free
// text `workspace.address` is empty in every business that gave its address in
// parts, so a document that reads it prints a letterhead without an address.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Who may read the free text beside the workspace itself, whose
/// `addressOnPaper` is the one builder: the electronic party's street,
/// the form that keeps the stored value and the legal identity that edits it.
const _readers = {
  'lib/features/money/presentation/e_invoice_identity.dart',
  'lib/features/money/presentation/screens/legal_identity_screen.dart',
  'lib/features/workspace/presentation/screens/workspace_settings_form.dart',
};

/// A read of the business's free address text.
final _read = RegExp(r'\b(workspace|liveWorkspace|space|business|ws|w)[?!]?\.address\b');

void main() {
  test('only the seller address builder reads the free address text of a business', () {
    final found = <String>[];
    for (final file in handWrittenDartFiles('lib')) {
      final path = file.path;
      // the demo plays the server, which freezes the free text on an invoice
      if (path.startsWith('lib/core/demo/') || _readers.contains(path)) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_read.hasMatch(lines[i])) found.add('$path:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(found, isEmpty, reason: 'Use sellerAddressOf(workspace: …) or sellerLetterhead(…) of '
        'lib/features/money/domain/seller_address.dart: workspace.address is empty in a business '
        'that gave its address in parts.');
  });
}
