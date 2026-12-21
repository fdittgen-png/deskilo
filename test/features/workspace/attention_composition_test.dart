// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How What needs you puts its sources together: a part that cannot be read
// never blanks the list nor reads as "nothing needs you"; the same person is
// said once when a join request is both a decision and a person asking to
// join; the count of people asking to join is for whoever may admit them; and
// a line whose age is not known prints no "waiting since".
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

/// A person asking to join since [daysAgo] days.
Member _asking(String id, int daysAgo) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.pending,
  system: SystemColumns(createdAt: _now.subtract(Duration(days: daysAgo))),
);

/// The join request of [memberId], waiting for my decision.
WorkspaceEvent _joinRequest(String memberId) => WorkspaceEvent(
  id: 'join-$memberId',
  workspaceId: 'ws-1',
  type: EventType.memberJoin,
  action: EventAction.created,
  actorMemberId: memberId,
  subjectMemberId: memberId,
  payload: const {},
  status: EventStatus.pending,
  createdAt: _now.subtract(const Duration(days: 1)),
);

/// The overrides of a business where [asking] wait to join and [decisions]
/// wait for me, for a person holding [held].
List<Override> _business({
  required List<Member> asking,
  required Future<List<WorkspaceEvent>> Function() decisions,
  Set<WorkspacePermission> held = const {WorkspacePermission.manageMembers},
}) => [
  ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
  enabledFeaturesSyncProvider.overrideWithValue(
    WorkspaceFeature.values.toSet(),
  ),
  myPermissionsProvider.overrideWithValue(held),
  workspaceMembersProvider.overrideWith((ref) async => asking),
  myPendingEventsProvider.overrideWith((ref) => decisions()),
  // Whoever manages the members also answers the links other businesses
  // ask for: none asked here, so only the parts under test speak.
  askedBillingPartyLinksProvider.overrideWith((ref, id) async => const []),
  testReadyWorkspaceContext(),
];

/// The lines of What needs you under [overrides].
Future<List<Attention>> _lines(List<Override> overrides) async {
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  final keep = container.listen(attentionProvider, (_, _) {});
  addTearDown(keep.close);
  return container.read(attentionProvider.future);
}

void main() {
  group('a part that cannot be read', () {
    test('leaves the other lines, and one row names it', () async {
      final lines = await _lines(
        _business(
          asking: [_asking('a', 2)],
          decisions: () async => throw StateError('events unreadable'),
        ),
      );
      expect(
        [for (final l in lines) (l.action, l.subject)],
        [
          (AttentionAction.retryRead, 'events'),
          (AttentionAction.admit, 'members'),
        ],
        reason:
            'the people asking to join still show; the decisions that '
            'could not be read are one row heading the list',
      );
      expect(
        lines.last.route,
        '/members/a',
        reason: 'one person waiting opens that person',
      );
    });

    testWidgets('is never the answer "nothing needs you", and a tap reads it '
        'again', (tester) async {
      var reads = 0;
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _business(
            asking: const [],
            decisions: () async {
              reads++;
              if (reads == 1) throw StateError('events unreadable');
              return const [];
            },
          ),
          child: const MaterialApp(home: AttentionScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(AttentionScreen.emptyKey), findsNothing);
      expect(find.text('Your decisions could not be read'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Your decisions could not be read'));
      await tester.pumpAndSettle();

      expect(reads, 2, reason: 'the tap reads the part again');
      expect(
        find.byKey(AttentionScreen.emptyKey),
        findsOneWidget,
        reason:
            'once every part answered nothing, the answer is "nothing '
            'needs you"',
      );
    });
  });

  group('the same person is said once', () {
    test(
      'a join request is its decision, not also a person to admit',
      () async {
        final lines = await _lines(
          _business(
            asking: [_asking('a', 2)],
            decisions: () async => [_joinRequest('a')],
          ),
        );
        expect([for (final l in lines) l.action], [AttentionAction.decide]);
      },
    );

    test(
      'the others asking to join are still counted, with their own wait',
      () async {
        final lines = await _lines(
          _business(
            asking: [_asking('a', 5), _asking('b', 3)],
            decisions: () async => [_joinRequest('a')],
          ),
        );
        final admit = lines.singleWhere(
          (l) => l.action == AttentionAction.admit,
        );
        expect(admit.count, 1);
        expect(admit.waitingSince, _now.subtract(const Duration(days: 3)));
        expect(
          lines.where((l) => l.action == AttentionAction.decide),
          hasLength(1),
        );
      },
    );
  });

  test(
    'an administrator who may not manage members has no "Admit" line',
    () async {
      final lines = await _lines(
        _business(
          asking: [_asking('a', 2)],
          decisions: () async => const [],
          held: const {
            WorkspacePermission.manageConfiguration,
            WorkspacePermission.viewFinances,
          },
        ),
      );
      expect(lines.where((l) => l.action == AttentionAction.admit), isEmpty);
    },
  );

  testWidgets('a line whose age is not known prints no "waiting since"', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          attentionProvider.overrideWith(
            (ref) async => [
              const Attention(
                kind: AttentionKind.month,
                subject: 'invoicing',
                action: AttentionAction.issue,
                count: 3,
              ),
              Attention(
                kind: AttentionKind.person,
                subject: 'members',
                action: AttentionAction.admit,
                waitingSince: _now,
              ),
            ],
          ),
        ],
        child: const MaterialApp(home: AttentionScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final invoicing = find.ancestor(
      of: find.text('Invoice 3 members for the month'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: invoicing,
        matching: find.textContaining('Waiting since'),
      ),
      findsNothing,
    );
    expect(
      find.textContaining('Waiting since'),
      findsOneWidget,
      reason: 'the line whose age is known still says it',
    );
  });
}
