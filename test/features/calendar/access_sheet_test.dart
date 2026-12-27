// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who can see my data: opened from Privacy in Me, it lists who may read the calendar's entries, and who did.
import 'package:deskilo/features/calendar/domain/calendar_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_my_account.dart';
import '../../helpers/screens/calendar_hub.dart';
import '../../helpers/which_me.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('it names who read my finances, and when', (tester) async {
    final (:calendar, workspace: _) = await pumpHub(tester, also: [newMe()]);
    calendar.log.add(
      DataAccessEntry(
        id: 'a1',
        actorMemberId: 'member-2',
        subjectMemberId: 'member-1',
        category: 'finances',
        at: kTestNow,
      ),
    );
    await openMyPrivacy(tester);
    // the row stands with the business, below what is about the person
    await tester.ensureVisible(_key('privacy-who-can-see'));
    await tester.pumpAndSettle();
    await tester.tap(_key('privacy-who-can-see'));
    await tester.pumpAndSettle();
    expect(_key('access-sheet'), findsOneWidget);
    await tester.scrollUntilVisible(
      _key('access-log-a1'),
      200,
      scrollable: find.descendant(of: _key('access-sheet'), matching: find.byType(Scrollable)).first,
    );
    expect(_key('access-log-a1'), findsOneWidget);
  });
}
