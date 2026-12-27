// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question "who is here already" for the tests of the forms: answers with what the test says and keeps what was sent.
import 'dart:async';

import 'package:deskilo/core/people/same_person.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Types [text] in the field [key] of a form and leaves it, which is when the form asks.
Future<void> leaveField(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.enterText(find.byKey(ValueKey(key)), text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

/// Scrolls to [key] and taps it.
Future<void> pressKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Answers with [hits], fails while the test says so, and keeps every question and every pair.
class RecordedSamePerson implements SamePersonPort {
  List<PersonHit> hits = const [];
  bool fails = false;

  /// How many pairs fail before one is written.
  int tellFailures = 0;

  /// Holds the next answer back until the test completes it.
  Completer<SamePersonAnswer>? holdNext;

  final asked = <PersonFacts>[];
  final told = <({PersonHitKind kind, String id, List<String> others, String requestId})>[];

  @override
  Future<SamePersonAnswer> ask(String workspaceId, PersonFacts facts) async {
    asked.add(facts);
    if (holdNext case final held?) {
      holdNext = null;
      return held.future;
    }
    if (fails) throw StateError('no answer');
    return (hits: hits, more: false);
  }

  @override
  Future<void> tellApart(
    String workspaceId, {
    required PersonHitKind kind,
    required String id,
    required List<PersonHit> others,
    required String requestId,
  }) async {
    told.add((kind: kind, id: id, others: [for (final o in others) o.id], requestId: requestId));
    if (tellFailures-- > 0) throw StateError('no answer');
  }
}
