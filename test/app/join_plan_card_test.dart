// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever accepts a request to join reads the plan behind it and its price, as the server will give it.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/waiting_request.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/new_member_defaults.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

/// Shows the card of a request to join by a member on the share 50, in a business whose new members get 100.
Future<void> _card(WidgetTester tester, {bool money = true, Map<String, dynamic> payload = const {}}) async {
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: {'moneyTab': money});
  final id = space.workspaces.single.id;
  space.otherMembers.add(
    Member(
      id: 'joins',
      workspaceId: id,
      userId: 'u-joins',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.pending,
      subscriptionPct: 50,
    ),
  );
  space.newMemberDefaults[id] = const NewMemberDefaults(configured: true);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: space),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WaitingRequest(
            line: 'New member',
            event: WorkspaceEvent(
              id: 'e1',
              workspaceId: id,
              type: EventType.memberJoin,
              action: EventAction.submitted,
              actorMemberId: 'joins',
              subjectMemberId: 'joins',
              payload: payload,
              status: EventStatus.pending,
              createdAt: DateTime.utc(2027, 1, 2),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final plan = find.textContaining('They will be on the plan');

  testWidgets('the share on the row of the person, with its price', (tester) async {
    await _card(tester);
    expect(tester.widget<Text>(plan).data, allOf(contains('50'), contains('a month')));
  });

  testWidgets('who comes back gets what a new member gets', (tester) async {
    await _card(tester, payload: const {'returning': true});
    expect(tester.widget<Text>(plan).data, contains('100'));
  });

  testWidgets('a business that charges no plan says nothing', (tester) async {
    await _card(tester, money: false);
    expect(plan, findsNothing);
  });
}
