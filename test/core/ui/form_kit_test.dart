// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the form kit keeps its promises — controllers are created on
// demand and disposed once; a field shows its error under itself; a form
// sheet stays open with the reason when the submit is refused, cannot be
// submitted twice while saving, closes with true on success, and disposes
// what it was given when it goes away; a per-field check shows each
// problem under its own field, submits nothing until there are none, and
// clears a field's problem as soon as that field is edited.
import 'dart:async';

import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<bool?> _openSheet(
  WidgetTester tester,
  Future<String?> Function() onSubmit, {
  VoidCallback? onDispose,
  FieldErrors Function()? validate,
  FieldErrors Function()? refusedFields,
}) async {
  bool? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showAppFormSheet(
                context,
                AppFormSheet(
                  title: 'New thing',
                  submitLabel: 'Save',
                  submitKey: const ValueKey('save'),
                  onSubmit: onSubmit,
                  onDispose: onDispose,
                  validate: validate,
                  refusedFields: refusedFields,
                  builder: (context, refresh) => [
                    AppTextField(
                      key: const ValueKey('name'),
                      controller: TextEditingController(),
                      label: 'Name',
                      fieldKey: 'name',
                    ),
                    AppTextField(
                      controller: TextEditingController(),
                      label: 'City',
                      fieldKey: 'city',
                    ),
                  ],
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  test('controllers are made on demand, trimmed, and disposed once', () {
    final fields = FormControllers({'name': '  Ana  '});
    expect(fields.text('name'), 'Ana');
    fields['city'].text = 'Lyon';
    expect(fields.values, {'name': 'Ana', 'city': 'Lyon'});
    fields
      ..dispose()
      ..dispose(); // a second call is harmless
  });

  testWidgets('a field shows its error under itself', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppTextField(
            controller: TextEditingController(),
            label: 'E-mail',
            error: 'Enter an e-mail address.',
            autofillHints: const [AutofillHints.email],
          ),
        ),
      ),
    );
    expect(find.text('Enter an e-mail address.'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofillHints, [AutofillHints.email]);
  });

  testWidgets('a refused submit keeps the sheet open with the reason', (
    tester,
  ) async {
    var answer = 'Name the thing.';
    await _openSheet(tester, () async => answer.isEmpty ? null : answer);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.text('Name the thing.'), findsOneWidget);
    expect(find.text('New thing'), findsOneWidget, reason: 'still open');

    answer = '';
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(find.text('New thing'), findsNothing, reason: 'closed on success');
  });

  testWidgets('#5136 — a save that throws ends the wait: the sheet says it '
      'failed and can be sent again', (tester) async {
    var calls = 0;
    await _openSheet(tester, () async {
      calls++;
      if (calls == 1) throw StateError('no answer (test)');
      return null;
    });
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    // The cause is not known: the sentence says so, and where to report it.
    expect(
      find.textContaining(
        'Not saved. Try again. The app could not determine the cause. If it happens again, report it at '
        '${ProblemReport.issuesUrl} or write to ${ProblemReport.contact}.',
      ),
      findsOneWidget,
    );
    expect(find.text('New thing'), findsOneWidget, reason: 'still open');
    expect(
      tester.widget<FilledButton>(find.byKey(const ValueKey('save'))).onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pump();
    expect(calls, 2, reason: 'sent again');
  });

  testWidgets('saving cannot be pressed twice, and the sheet disposes what '
      'it was given', (tester) async {
    final gate = Completer<String?>();
    var calls = 0;
    var disposed = 0;
    await _openSheet(tester, () {
      calls++;
      return gate.future;
    }, onDispose: () => disposed++);
    final name = tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('save')),
            matching: find.byType(Text),
          ),
        )
        .data!;
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byKey(const ValueKey('save'))).onPressed,
      isNull,
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('save'))).label,
      name,
      reason: 'a screen reader still hears which button is at work',
    );
    await tester.tap(find.byKey(const ValueKey('save')), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);
    gate.complete(null);
    await tester.pumpAndSettle();
    expect(disposed, 1);
  });

  testWidgets('field problems sit under their fields, block the submit, and '
      'clear when the field is edited', (tester) async {
    var submits = 0;
    var errors = <String, String>{'name': 'Name the thing.'};
    await _openSheet(tester, () async {
      submits++;
      return null;
    }, validate: () => errors);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('name')),
        matching: find.text('Name the thing.'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
    expect(submits, 0, reason: 'nothing is submitted while a field is wrong');

    await tester.enterText(find.byKey(const ValueKey('name')), 'Desk');
    await tester.pump();
    expect(
      find.text('Name the thing.'),
      findsNothing,
      reason: 'editing the field clears its problem',
    );

    errors = {};
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(submits, 1);
    expect(find.text('New thing'), findsNothing, reason: 'closed on success');
  });

  testWidgets('a refusal that names a field is said under it, not above '
      'the buttons', (tester) async {
    var refused = <String, String>{'city': 'No such city.'};
    await _openSheet(
      tester,
      () async => refused.isEmpty ? null : 'refused',
      refusedFields: () => refused,
    );
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(find.text('No such city.'), findsOneWidget);
    expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
    expect(find.text('New thing'), findsOneWidget, reason: 'still open');

    refused = {};
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(find.text('New thing'), findsNothing, reason: 'closed on success');
  });
}
