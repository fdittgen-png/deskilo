// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5000 -- the kit's choice controls that save the moment they change: a saved change shows the new value and offers
// Undo, which saves the previous value; a refused change shows the refusal under the control and the value saved last;
// while a change saves, the control cannot be changed again and shows its progress.
import 'dart:async';

import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/core/ui/form_commit_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

bool _switchOn(WidgetTester tester) => tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

Future<void> _pumpSwitch(WidgetTester tester, CommitChoice<bool> onCommit) => pumpApp(
  tester,
  Scaffold(
    body: AppCommitSwitchRow(key: const ValueKey('publish'), title: 'Publish', value: false, onCommit: onCommit),
  ),
);

void main() {
  testWidgets('a saved change shows the new value, and Undo saves the previous one', (tester) async {
    final saved = <bool>[];
    await _pumpSwitch(tester, (v) async {
      saved.add(v);
      return null;
    });

    await tester.tap(_key('publish'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(saved, [true]);
    expect(_switchOn(tester), isTrue);
    expect(find.byKey(CommitKeys.failure), findsNothing);
    expect(find.text('Saved'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500)); // the snackbar has slid in
    await tester.tap(find.byKey(CommitKeys.undo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(saved, [true, false]);
    expect(_switchOn(tester), isFalse);
  });

  testWidgets('a refused change shows the refusal under the control and the value saved last', (tester) async {
    await _pumpSwitch(tester, (_) async => 'You may not publish here.');

    await tester.tap(_key('publish'));
    await tester.pump();

    expect(find.byKey(CommitKeys.failure), findsOneWidget);
    expect(find.text('You may not publish here.'), findsOneWidget);
    expect(_switchOn(tester), isFalse);
    expect(find.byKey(CommitKeys.undo), findsNothing);
  });

  testWidgets('a change that throws is shown as not saved and reverted', (tester) async {
    await _pumpSwitch(tester, (_) async => throw StateError('offline'));

    await tester.tap(_key('publish'));
    await tester.pump();

    expect(find.text('Not saved. Try again.'), findsOneWidget);
    expect(_switchOn(tester), isFalse);
  });

  testWidgets('while a change saves the control shows its progress and cannot be changed again', (tester) async {
    final answer = Completer<String?>();
    var calls = 0;
    await _pumpSwitch(tester, (_) {
      calls++;
      return answer.future;
    });

    await tester.tap(_key('publish'));
    await tester.pump();

    expect(find.byKey(CommitKeys.busy), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged, isNull);
    expect(_switchOn(tester), isTrue, reason: 'the value being saved is shown while it saves');

    await tester.tap(_key('publish'));
    await tester.pump();
    expect(calls, 1);

    answer.complete(null);
    await tester.pump();
    expect(find.byKey(CommitKeys.busy), findsNothing);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged, isNotNull);
  });

  testWidgets('choice chips save the chosen one, keep a choice that is not enabled closed, and revert a refusal',
      (tester) async {
    final saved = <String>[];
    String? refusal;
    await pumpApp(
      tester,
      Scaffold(
        body: AppCommitChoiceChips<String>(
          label: 'Shown to',
          selected: 'off',
          choices: const [
            AppChoice(value: 'off', label: 'Hidden', key: ValueKey('off')),
            AppChoice(value: 'members', label: 'Members', key: ValueKey('members')),
            AppChoice(value: 'all', label: 'All', key: ValueKey('all'), enabled: false),
          ],
          onCommit: (v) async {
            saved.add(v);
            return refusal;
          },
        ),
      ),
    );

    expect(find.text('Shown to'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_key('all')).onSelected, isNull);

    await tester.tap(_key('members'));
    await tester.pump();
    expect(saved, ['members']);
    expect(tester.widget<ChoiceChip>(_key('members')).selected, isTrue);

    refusal = 'Refused.';
    await tester.tap(_key('off'));
    await tester.pump();
    expect(saved, ['members', 'off']);
    expect(find.text('Refused.'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_key('members')).selected, isTrue);
    expect(tester.widget<ChoiceChip>(_key('off')).selected, isFalse);
  });
}
