// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One short text asked over a form: nothing blank is answered, going back answers nothing, and the text comes back trimmed.
import 'package:deskilo/core/ui/ask_text_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a blank text is not answered, going back answers nothing, a text is trimmed', (tester) async {
    final answers = <String?>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(await askText(context, title: 'New kind', label: 'Kind of room', maxLength: 40)),
            child: const Text('Ask'),
          ),
        ),
      ),
    ));
    Finder key(String k) => find.byKey(ValueKey(k));
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Ask'));
    await tester.enterText(key('ask-text-field'), '  ');
    await tester.pump();
    expect(tester.widget<FilledButton>(key('ask-text-save')).onPressed, isNull);
    await tap(key('ask-text-cancel'));
    await tap(find.text('Ask'));
    await tester.enterText(key('ask-text-field'), ' Studio ');
    await tester.pump();
    await tap(key('ask-text-save'));
    expect(answers, [null, 'Studio']);
  });
}
