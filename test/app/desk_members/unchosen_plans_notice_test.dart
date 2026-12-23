// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plans nobody chose, above the members: the words with the number and
// the amount, who they are, the tap that takes the plans away, the list that
// changed meanwhile, and the person who may not see it.
import 'package:deskilo/app/desk_members/unchosen_plans_notice.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart';

const _names = ['Ana', 'Bob', 'Cleo', 'Dan', 'Eva'];
const _fee = 25000;

/// A business where [people] members have a full plan nobody chose.
FakeWorkspaceRepository _space({int people = 5}) {
  final space = FakeWorkspaceRepository.withWorkspace();
  for (final (i, name) in _names.take(people).indexed) {
    final id = 'member-${i + 2}';
    space
      ..otherMembers.add(Member(
        id: id,
        workspaceId: 'ws-1',
        userId: 'user-${i + 2}',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      ))
      ..memberNames[id] = name
      ..unchosenPlanFees[id] = _fee;
  }
  return space;
}

Future<void> _open(
  WidgetTester tester,
  FakeWorkspaceRepository space, {
  Size size = const Size(1440, 900),
  Set<WorkspacePermission>? permissions,
}) => pumpRoute(
  tester,
  '/members',
  size: size,
  overrides: [
    ...standardTestOverrides(workspace: space),
    if (permissions != null)
      myPermissionsProvider.overrideWithValue(permissions),
  ],
);

final _notice = find.byKey(const ValueKey('unchosen-plans'));
final _clear = find.byKey(const ValueKey('unchosen-plans-clear'));
const _words = '5 people have a plan nobody chose: €1,250.00 a month';

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('says how many people and what they cost a month '
        '(${width.toInt()} wide)', (tester) async {
      await _open(tester, _space(), size: Size(width, 900));
      expect(find.text(_words), findsOneWidget);
      expect(find.text('See them').hitTestable(), findsOneWidget);
      expect(find.text('Take these plans away').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one person is said as one', (tester) async {
    await _open(tester, _space(people: 1));
    expect(find.text('1 person has a plan nobody chose: €250.00 a month'),
        findsOneWidget);
  });

  testWidgets('See them lists each person with the share and the amount',
      (tester) async {
    await _open(tester, _space());
    await tester.tap(find.byKey(const ValueKey('unchosen-plans-see')));
    await tester.pumpAndSettle();
    expect(find.byType(UnchosenPlanPeople), findsOneWidget);
    final cleo = find.byKey(const ValueKey('unchosen-plan-member-4'));
    expect(find.descendant(of: cleo, matching: find.text('Cleo')),
        findsOneWidget);
    expect(find.descendant(of: cleo, matching: find.text('100% · €250.00 a month')),
        findsOneWidget);
  });

  testWidgets('the tap takes the plans away and the notice goes',
      (tester) async {
    final space = _space();
    await _open(tester, space);
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(space.otherMembers.map((m) => m.subscriptionPct), everyElement(0));
    expect(find.text('5 people have no plan now.'), findsOneWidget);
    expect(_notice, findsNothing);
  });

  testWidgets('where plan changes need approval it says how many wait',
      (tester) async {
    final space = _space()
      ..askShareChange = (_, {required before, required after}) => true;
    await _open(tester, space);
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(space.otherMembers.map((m) => m.subscriptionPct), everyElement(100));
    expect(find.text('5 changes wait for a decision.'), findsOneWidget);
  });

  testWidgets('a list that changed meanwhile is refused and read again',
      (tester) async {
    final space = _space();
    await _open(tester, space);
    space.unchosenPlanFees.remove('member-2');
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(space.otherMembers.map((m) => m.subscriptionPct), everyElement(100),
        reason: 'nothing changes that the person has not seen');
    expect(find.textContaining('This changed in the meantime'), findsOneWidget);
    expect(find.text('4 people have a plan nobody chose: €1,000.00 a month'),
        findsOneWidget);
  });

  testWidgets('nothing is said where every plan was chosen', (tester) async {
    await _open(tester, _space(people: 0));
    expect(_notice, findsNothing);
  });

  testWidgets('who may not manage members is not told', (tester) async {
    await _open(tester, _space(),
        permissions: {WorkspacePermission.viewFinances});
    expect(_notice, findsNothing);
  });
}
