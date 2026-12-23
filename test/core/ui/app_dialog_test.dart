// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A dialog's texts reach a screen reader. In a browser the node that says "dialog" never passes on words of its own, so
// a text that ends up in that node is drawn and never heard.
import 'package:deskilo/core/ui/app_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// A title and a total beside a button, as a preview of a report has them.
const _content = Column(children: [Text('Trial balance'), Text('Grand total'), CloseButton()]);

/// The words in the node that says "dialog".
String _saidByTheDialog() =>
    find.semantics.byPredicate((node) => node.role == SemanticsRole.dialog).evaluate().single.label;

void main() {
  for (final (name, dialog) in [
    ('a dialog', const AppDialog(child: _content)),
    ('a dialog over the whole window', const AppDialog.fullscreen(child: _content)),
  ]) {
    testWidgets('$name: each text is a node of its own, none is left in the node of the dialog', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(home: dialog));
      expect(_saidByTheDialog(), isEmpty);
      expect(find.semantics.byLabel('Trial balance'), findsOne);
      expect(find.semantics.byLabel('Grand total'), findsOne);
      semantics.dispose();
    });
  }

  testWidgets("Flutter's own dialog keeps them: once it no longer does, AppDialog has no reason left", (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: Dialog(child: _content)));
    expect(_saidByTheDialog(), contains('Grand total'));
    semantics.dispose();
  });
}
