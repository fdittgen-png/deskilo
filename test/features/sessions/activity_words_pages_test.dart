// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio with yoga beside languages: the class, the appointment and the roster of each speak its own words, on a phone
// and on a desktop. A business without activities, and one whose categories could not be read, keeps its own word.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'activity_words_kit.dart';

/// Finds [text] in the details of a class.
Finder _inDetails(String text) =>
    find.descendant(of: find.byKey(const ValueKey('class-offer')), matching: find.textContaining(text));

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width each class says who gives it in its own word', (tester) async {
      await pumpActivities(tester, width, CategoryRead.activities, '/sessions/book?session=lang');
      expect(_inDetails('Tutor: '), findsOneWidget);
      await pumpActivities(tester, width, CategoryRead.activities, '/sessions/book?session=yoga');
      expect(_inDetails('Teacher: '), findsOneWidget);
      for (final read in [CategoryRead.plain, CategoryRead.failed]) {
        await pumpActivities(tester, width, read, '/sessions/book?session=lang');
        expect(find.byKey(const ValueKey('class-offer')), findsOneWidget);
        expect(_inDetails('Tutor'), findsNothing);
        expect(_inDetails('Teacher: '), findsNothing);
      }
    });

    testWidgets('at $width an appointment asks for the person in the word of its service', (tester) async {
      await pumpActivities(tester, width, CategoryRead.activities, '/sessions/appointment');
      await tester.tap(find.byKey(const ValueKey('appointment-service-lang')));
      await tester.pumpAndSettle();
      expect(saidUnder(tester, 'appointment-practitioner-title'), 'Tutor');
      await tester.tap(find.byKey(const ValueKey('appointment-service-yoga')));
      await tester.pumpAndSettle();
      expect(saidUnder(tester, 'appointment-practitioner-title'), 'Teacher');
      for (final read in [CategoryRead.plain, CategoryRead.failed]) {
        await pumpActivities(tester, width, read, '/sessions/appointment');
        expect(saidUnder(tester, 'appointment-practitioner-title'), 'With whom');
      }
    });

    testWidgets('at $width a roster says who comes and who gives it in its own words', (tester) async {
      await pumpActivities(tester, width, CategoryRead.activities, '/sessions/roster/lang');
      expect(saidUnder(tester, 'roster-participants'), 'Students');
      expect(find.textContaining('Tutor: Ana'), findsOneWidget);
      await pumpActivities(tester, width, CategoryRead.activities, '/sessions/roster/yoga');
      expect(saidUnder(tester, 'roster-participants'), 'Participants');
      expect(find.textContaining('Teacher: Ana'), findsOneWidget);
      for (final read in [CategoryRead.plain, CategoryRead.failed]) {
        await pumpActivities(tester, width, read, '/sessions/roster/lang');
        expect(saidUnder(tester, 'roster-participants'), 'Participants');
        expect(find.textContaining('Tutor'), findsNothing);
        expect(find.textContaining('Ana'), findsOneWidget);
      }
    });
  }
}
