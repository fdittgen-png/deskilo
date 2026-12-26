// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The events feed narrates activity and offers a pending decision only to
// someone allowed to take it (#107, #434).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/theme/status_colors.dart';
import 'package:deskilo/features/events/domain/event_decision.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/events.dart';

void main() {
  testWidgets(
      'an expense pending card is NOT offered to its submitter (bug #107)',
      (tester) async {
    // Viewer member-1 is an admin AND the expense submitter; member-2 is
    // another active admin → the other admin decides, not the submitter.
    final events = FakeEventRepository()
      ..events.add(
        event(
          id: 'evt-exp',
          type: EventType.expense,
          action: EventAction.submitted,
          status: EventStatus.pending,
        ),
      );
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
      ..otherMembers.add(
        const Member(
          id: 'member-2',
          workspaceId: 'ws-1',
          userId: 'user-2',
          isAdmin: true,
          isOwner: false,
          status: MemberStatus.active,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          events: events,
          workspace: workspace,
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openAlertsTab(tester);

    expect(find.text('To decide'), findsNothing);
    expect(find.text('Accept'), findsNothing);
  });

  testWidgets('NO self-validation (#434): even a solo admin cannot '
      'decide their own expense — it waits for another person',
      (tester) async {
    final events = FakeEventRepository()
      ..events.add(
        event(
          id: 'evt-exp',
          type: EventType.expense,
          action: EventAction.submitted,
          status: EventStatus.pending,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(events: events),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openAlertsTab(tester);

    expect(find.text('Accept'), findsNothing,
        reason: 'only another person validates — the event stays '
            'pending until one exists or it expires');
  });

  testWidgets('the feed narrates a self-service booking', (tester) async {
    await pumpEvents(tester, seed: [event()]);

    expect(find.text('Flo booked A1'), findsOneWidget);
  });

  testWidgets('admin-for-other events carry the for-subject suffix',
      (tester) async {
    await pumpEvents(
      tester,
      seed: [
        event(actor: 'member-2', status: EventStatus.confirmed),
      ],
    );

    expect(find.text('Ana booked A1 for Flo'), findsOneWidget);
  });

  testWidgets('pending event for me is pinned and can be accepted',
      (tester) async {
    final repo = await pumpEvents(
      tester,
      seed: [
        event(
          actor: 'member-2',
          status: EventStatus.pending,
        ),
      ],
    );

    expect(find.text('To decide'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(repo.events.single.status, EventStatus.confirmed);
    expect(find.text('To decide'), findsNothing);
  });

  testWidgets('declining a pending event rejects it', (tester) async {
    final repo = await pumpEvents(
      tester,
      seed: [
        event(
          actor: 'member-2',
          status: EventStatus.pending,
        ),
      ],
    );

    await tester.tap(find.byTooltip('Decline'));
    await tester.pump();
    expect(repo.events.single.isPending, isTrue, reason: 'the words are offered first');
    await tester.tap(find.byKey(const ValueKey('decline-send')));
    await tester.pumpAndSettle();

    expect(repo.events.single.status, EventStatus.rejected);
  });

  testWidgets(
      'a pending service charge added by an admin is pinned for the '
      'subject with name, quantity and amount (#129)', (tester) async {
    final repo = await pumpEvents(
      tester,
      seed: [serviceChargeEvent(actor: 'member-2')],
    );

    expect(find.text('To decide'), findsOneWidget);
    expect(find.text('Coffee ×2 — €3.00 for Flo'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(repo.events.single.status, EventStatus.confirmed);
  });

  testWidgets(
      'a self-reported service charge is NOT offered to its reporter '
      'while another admin exists (#129)', (tester) async {
    // Viewer member-1 is an admin AND the reporter; member-2 is another
    // active admin → the other admin decides, not the reporter.
    final events = FakeEventRepository()
      ..events.add(serviceChargeEvent());
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
      ..otherMembers.add(
        const Member(
          id: 'member-2',
          workspaceId: 'ws-1',
          userId: 'user-2',
          isAdmin: true,
          isOwner: false,
          status: MemberStatus.active,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          events: events,
          workspace: workspace,
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openAlertsTab(tester);

    expect(find.text('To decide'), findsNothing);
    expect(find.text('Accept'), findsNothing);
    // The charge is still told, among what waits for others.
    await openWaitingForOthers(tester);
    expect(find.text('Coffee ×2 — €3.00 for Flo'), findsOneWidget);
  });

  testWidgets(
      'a pending card shows validator checkmarks and quorum progress (#130)',
      (tester) async {
    // Ana (member-2) submitted an expense; the workspace default policy
    // wants 2 accepts and admin Bo (member-3) already gave one. Viewer
    // Flo (owner) is the missing validator.
    await pumpEvents(
      tester,
      seed: [
        event(
          id: 'evt-exp',
          type: EventType.expense,
          action: EventAction.submitted,
          actor: 'member-2',
          subject: 'member-2',
          status: EventStatus.pending,
        ),
      ],
      policies: [
        const ValidationPolicy(
          workspaceId: 'ws-1',
          requiredCount: 2,
          adminsMayValidate: true,
          eligibleAdminIds: [],
          ownerRequired: false,
        ),
      ],
      decisions: [
        EventDecision(
          id: 'dec-1',
          eventId: 'evt-exp',
          memberId: 'member-3',
          accept: true,
          decidedBySystem: false,
          decidedAt: kTestNow,
        ),
      ],
      otherMembers: [adminMember('member-2'), adminMember('member-3')],
    );

    expect(find.text('To decide'), findsOneWidget);
    expect(find.textContaining('Validated by Bo'), findsOneWidget);
    expect(find.textContaining('1/2 validations'), findsOneWidget);
  });

  testWidgets(
      'an accept below the quorum keeps the event pending and moves it '
      'off my pile (#130)', (tester) async {
    final repo = await pumpEvents(
      tester,
      seed: [
        event(
          id: 'evt-exp',
          type: EventType.expense,
          action: EventAction.submitted,
          actor: 'member-2',
          subject: 'member-2',
          status: EventStatus.pending,
        ),
      ],
      policies: [
        const ValidationPolicy(
          workspaceId: 'ws-1',
          requiredCount: 2,
          adminsMayValidate: true,
          eligibleAdminIds: [],
          ownerRequired: false,
        ),
      ],
      otherMembers: [adminMember('member-2'), adminMember('member-3')],
    );

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    // 1 of 2 accepts: still pending server-side, no longer offered to me:
    // it waits for others now, with my decision and the quorum progress.
    expect(repo.events.single.status, EventStatus.pending);
    expect(find.text('Accept'), findsNothing);
    await openWaitingForOthers(tester);
    expect(find.textContaining('Validated by Flo'), findsOneWidget);
    expect(find.textContaining('1/2 validations'), findsOneWidget);
  });

  testWidgets(
      'a confirmed feed card lists who validated, including a System '
      'sweep row (#130)', (tester) async {
    await pumpEvents(
      tester,
      seed: [
        event(
          actor: 'member-2',
          status: EventStatus.confirmed,
        ),
      ],
      decisions: [
        EventDecision(
          id: 'dec-1',
          eventId: 'evt-1',
          memberId: 'member-1',
          accept: true,
          decidedBySystem: false,
          decidedAt: DateTime.utc(2026, 7, 8, 9),
        ),
        EventDecision(
          id: 'dec-2',
          eventId: 'evt-1',
          accept: true,
          decidedBySystem: true,
          decidedAt: DateTime.utc(2026, 7, 9, 3),
        ),
      ],
    );

    expect(find.textContaining('Validated by Flo'), findsOneWidget);
    expect(find.textContaining('Validated by System'), findsOneWidget);
  });

  testWidgets('category filter narrows the feed (#581)', (tester) async {
    await pumpEvents(
      tester,
      seed: [
        event(),
        event(id: 'evt-2', type: EventType.payment),
      ],
    );

    expect(find.text('Flo booked A1'), findsOneWidget);

    await openAlertFilters(tester);
    await tester.tap(find.byKey(const ValueKey('notif-cat-money')));
    await tester.pumpAndSettle();

    expect(find.text('Flo booked A1'), findsNothing);
  });

  testWidgets('pull-to-refresh surfaces events created elsewhere (#111)',
      (tester) async {
    final repo = await pumpEvents(tester);
    expect(find.text('No events yet.'), findsOneWidget);

    repo.events.add(event());
    await tester.fling(
      find.text('No events yet.'),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('Flo booked A1'), findsOneWidget);
  });

  group('semantic validation colors (#196)', () {
    EventDecision decision({
      required String id,
      required bool accept,
      String? memberId,
      String eventId = 'evt-1',
    }) =>
        EventDecision(
          id: id,
          eventId: eventId,
          memberId: memberId,
          accept: accept,
          decidedBySystem: false,
          decidedAt: DateTime.utc(2026, 7, 8, 9),
        );

    testWidgets(
        'feed decision rows show a green check for accepts and a red '
        'cross for refusals; a rejected event gets a red cross trailing',
        (tester) async {
      // Quorum story: Bo accepted, Flo declined → the event is rejected.
      await pumpEvents(
        tester,
        seed: [
          event(
            actor: 'member-2',
            status: EventStatus.rejected,
          ),
        ],
        decisions: [
          decision(id: 'dec-1', accept: true, memberId: 'member-3'),
          decision(id: 'dec-2', accept: false, memberId: 'member-1'),
        ],
      );

      // Accepted decision: green outlined check + localized text.
      final check =
          tester.widget<Icon>(find.byIcon(Icons.check_circle_outline));
      expect(check.color, AppStatusColors.success);
      expect(find.textContaining('Validated by Bo'), findsOneWidget);

      // Refused decision row AND the rejected trailing: red crosses.
      final error = Theme.of(
        tester.element(find.byIcon(Icons.check_circle_outline)),
      ).colorScheme.error;
      final crosses =
          tester.widgetList<Icon>(find.byIcon(Icons.cancel_outlined));
      expect(crosses, hasLength(2));
      for (final cross in crosses) {
        expect(cross.color, error);
      }
      expect(find.textContaining('Declined by Flo'), findsOneWidget);
    });

    testWidgets('an applied feed row carries a green check trailing',
        (tester) async {
      await pumpEvents(tester, seed: [event()]);

      final check =
          tester.widget<Icon>(find.byIcon(Icons.check_circle_outline));
      expect(check.color, AppStatusColors.success);
      expect(find.byIcon(Icons.hourglass_top), findsNothing);
    });

    testWidgets(
        'the pending card colors Accept green and Decline red with their '
        'check/cross icons', (tester) async {
      await pumpEvents(
        tester,
        seed: [
          event(
            actor: 'member-2',
            status: EventStatus.pending,
          ),
        ],
      );

      // FilledButton.icon / TextButton.icon build private subtypes, so
      // find.byType (exact runtimeType) misses them — use bySubtype.
      final acceptFinder = find.ancestor(
        of: find.text('Accept'),
        matching: find.bySubtype<FilledButton>(),
      );
      final accept = tester.widget<FilledButton>(acceptFinder);
      expect(
        accept.style?.backgroundColor?.resolve(const <WidgetState>{}),
        AppStatusColors.success,
      );
      expect(
        accept.style?.foregroundColor?.resolve(const <WidgetState>{}),
        AppStatusColors.onSuccess,
      );
      expect(
        find.descendant(of: acceptFinder, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );

      // #440: Decline is a compact IconButton now — same semantics,
      // error color and cross icon, 48dp target with tooltip.
      final declineFinder = find.byTooltip('Decline');
      final decline = tester.widget<IconButton>(
        find.ancestor(
          of: find.descendant(
              of: declineFinder, matching: find.byIcon(Icons.close)),
          matching: find.bySubtype<IconButton>(),
        ),
      );
      final error =
          Theme.of(tester.element(declineFinder)).colorScheme.error;
      expect(decline.color, error);
    });

    testWidgets(
        'the dark theme uses the lighter success tint on decisions, '
        'trailing marks and the Accept button', (tester) async {
      await pumpEvents(
        tester,
        themeMode: 'dark',
        seed: [
          event(
            actor: 'member-2',
            status: EventStatus.pending,
          ),
          event(id: 'evt-2', status: EventStatus.confirmed),
        ],
        decisions: [
          decision(
            id: 'dec-1',
            accept: true,
            memberId: 'member-3',
            eventId: 'evt-2',
          ),
        ],
      );

      final accept = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Accept'),
          matching: find.bySubtype<FilledButton>(),
        ),
      );
      expect(
        accept.style?.backgroundColor?.resolve(const <WidgetState>{}),
        AppStatusColors.successDark,
      );
      expect(
        accept.style?.foregroundColor?.resolve(const <WidgetState>{}),
        AppStatusColors.onSuccessDark,
      );

      // Decision row + confirmed trailing: both carry the dark tint.
      final checks =
          tester.widgetList<Icon>(find.byIcon(Icons.check_circle_outline));
      expect(checks, hasLength(2));
      for (final icon in checks) {
        expect(icon.color, AppStatusColors.successDark);
      }
    });
  });

  // #636 — the database already knew (payload.auto_validated + a
  // decided_by_system decision row), but no client surface said so. A
  // deletion the rule settled itself must read differently from one a
  // colleague reviewed.
  group('an auto-settled deletion is marked in the feed (#636)', () {
    WorkspaceEvent deletionEvent({
      String id = 'evt-del',
      bool auto = false,
    }) =>
        WorkspaceEvent(
          id: id,
          workspaceId: 'ws-1',
          type: EventType.reservationDelete,
          action: EventAction.submitted,
          actorMemberId: 'member-1',
          subjectMemberId: 'member-1',
          payload: {
            'reservation_id': 'res-1',
            'starts_at': '2026-07-08T09:00:00Z',
            'ends_at': '2026-07-08T17:00:00Z',
            'was_checked_in': true,
            if (auto) 'auto_validated': true,
          },
          status: EventStatus.confirmed,
          createdAt: kTestNow,
        );

    /// The subtitle's status lines — the row's "when", where the marker
    /// hangs as a `· suffix` (the pending card's quorum idiom). One
    /// entry per deletion row on screen, in feed order.
    List<String> statusLines(WidgetTester tester) {
      final tiles = find.ancestor(
        of: find.textContaining('asks to cancel'),
        matching: find.byType(ListTile),
      );
      return [
        for (var i = 0; i < tiles.evaluate().length; i++)
          tester
              .widget<Text>(
                find
                    .descendant(of: tiles.at(i), matching: find.byType(Text))
                    .at(1),
              )
              .data!,
      ];
    }

    String statusLine(WidgetTester tester) {
      final lines = statusLines(tester);
      expect(lines, hasLength(1));
      return lines.single;
    }

    testWidgets('the payload flag shows the marker', (tester) async {
      await pumpEvents(tester, seed: [deletionEvent(auto: true)]);

      expect(find.textContaining('Auto-validated'), findsOneWidget);
      expect(statusLine(tester), contains('· Auto-validated'));
      // The event line itself is untouched — the marker rides the
      // status line, it does not rewrite what happened.
      expect(find.textContaining('asks to cancel'), findsOneWidget);
    });

    testWidgets('a peer-reviewed deletion renders exactly as before',
        (tester) async {
      await pumpEvents(tester, seed: [deletionEvent()]);

      expect(find.textContaining('Auto-validated'), findsNothing);
      expect(statusLine(tester), isNot(contains('·  ')));
      expect(find.textContaining('asks to cancel'), findsOneWidget);
    });

    testWidgets('side by side, the two rows differ ONLY by the suffix',
        (tester) async {
      await pumpEvents(tester, seed: [
        deletionEvent(id: 'evt-plain'),
        deletionEvent(id: 'evt-auto', auto: true),
      ]);

      final lines = statusLines(tester);
      expect(lines, hasLength(2));
      final plain = lines.firstWhere((l) => !l.contains('Auto-validated'));
      expect(lines, contains('$plain · Auto-validated'));
    });

    testWidgets('no other feed row grows a marker', (tester) async {
      await pumpEvents(
        tester,
        seed: [
          event(id: 'evt-plain', status: EventStatus.confirmed),
        ],
      );
      expect(find.textContaining('Auto-validated'), findsNothing);
    });
  });

  // The page starts with what this person has to decide; what waits for somebody else is folded, named in words, and the
  // feed, the links and the filters follow.
  group('what I have to decide comes first', () {
    final forMe = event(id: 'evt-mine', actor: 'member-2', status: EventStatus.pending);
    final forAna = event(id: 'evt-theirs', type: EventType.expense, action: EventAction.submitted, status: EventStatus.pending);
    final booked = event(id: 'evt-done');
    const bell = ValueKey('shell-events-bell');
    const header = ValueKey('inbox-tab-alerts');
    final yesterday = kTestNow.subtract(const Duration(days: 1));

    /// What the button in the bar says when it is read out or pointed at.
    String bellWords(WidgetTester tester) => tester.getSemantics(find.byKey(bell)).tooltip;

    testWidgets('to decide, waiting for others, the feed, then the links and the filters', (tester) async {
      await pumpEvents(tester, seed: [booked, forAna, forMe], otherMembers: [adminMember('member-2')]);
      double top(Finder finder) => tester.getRect(finder).top;
      final order = [
        top(find.text('To decide')),
        top(find.text('Accept')),
        top(find.text('Waiting for others (1)')),
        top(find.text('Flo booked A1')),
        top(find.byKey(const ValueKey('inbox-messenger-door'))),
      ];
      expect(order, [...order]..sort());
      expect(top(find.byKey(const ValueKey('events-filter-toggle'))), greaterThan(order[3]));
      expect(find.byKey(const ValueKey('event-evt-theirs')), findsNothing, reason: 'closed at first');

      await openWaitingForOthers(tester);
      expect(find.byKey(const ValueKey('event-evt-theirs')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('events-waiting')), matching: find.text('Accept')),
        findsNothing,
        reason: 'it is not mine to decide',
      );
    });

    testWidgets('the button in the bar, the page and the chip say one number, while I read and after', (tester) async {
      await pumpEvents(
        tester,
        seed: [booked, forAna, forMe],
        otherMembers: [adminMember('member-2')],
        seenUntil: yesterday,
      );
      expect(bellWords(tester), endsWith('1 to decide, 2 new'));
      expect(find.descendant(of: find.byKey(bell), matching: find.text('3')), findsOneWidget);
      expect(find.descendant(of: find.byKey(header), matching: find.text('3')), findsOneWidget);
      expect(find.descendant(of: find.byKey(header), matching: find.text('1 to decide, 2 new')), findsOneWidget);
      expect(find.text('1 new'), findsOneWidget, reason: 'the closed section says that one of its requests is new');
      await openAlertFilters(tester);
      expect(find.text('Unread (3)'), findsOneWidget);

      await openMembersTab(tester);
      expect(bellWords(tester), endsWith('1 to decide, 0 new'), reason: 'what was read is not new any more');
    });

    testWidgets('nothing to decide leaves no empty box', (tester) async {
      await pumpEvents(tester, seed: [booked]);
      expect(find.text('To decide'), findsNothing);
      expect(find.byKey(const ValueKey('pending-decisions')), findsNothing);
      expect(find.byKey(const ValueKey('events-waiting')), findsNothing);
    });

    testWidgets('the chips stand behind one button that says how many are on', (tester) async {
      await pumpEvents(tester, seed: [booked]);
      expect(find.byKey(const ValueKey('notif-cat-money')), findsNothing);
      expect(find.text('Filter'), findsOneWidget);
      await openAlertFilters(tester);
      await tester.tap(find.byKey(const ValueKey('notif-cat-money')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('notes-filter-unread')));
      await tester.pump();
      expect(find.text('Filter (2)'), findsOneWidget);
    });

    testWidgets('a filter that hides a decision says so, and lifts in one tap', (tester) async {
      await pumpEvents(tester, seed: [booked, forMe]);
      await openAlertFilters(tester);
      await tester.tap(find.byKey(const ValueKey('notif-cat-money')));
      await tester.pump();
      expect(find.text('Accept'), findsNothing);
      await tester.tap(find.text('1 more to decide, hidden by the filter. Show all'));
      await tester.pump();
      expect(find.text('Accept'), findsOneWidget);
    });

    testWidgets('only the unread ones: the decisions stay', (tester) async {
      await pumpEvents(tester, seed: [booked, forMe]);
      await openAlertFilters(tester);
      await tester.tap(find.byKey(const ValueKey('notes-filter-unread')));
      await tester.pump();
      expect(find.text('Accept'), findsOneWidget);
    });
  });

  // A decision is one request: the buttons wait for its answer, and with the answer the row and the count go, before the
  // lists that follow are read.
  group('a decision shows with its answer', () {
    final forMe = event(id: 'evt-mine', actor: 'member-2', status: EventStatus.pending);
    const accept = ValueKey('pending-decisions-section-event-accept-evt-mine');
    const reject = ValueKey('pending-decisions-section-event-reject-evt-mine');

    /// Lets what is ready be drawn; a list still being read never settles.
    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    /// Opens the alerts over [repo].
    Future<void> open(WidgetTester tester, _SlowEvents repo, {List<Member> others = const []}) async {
      await tester.pumpWidget(ProviderScope(
        overrides: standardTestOverrides(
          events: repo..events.add(forMe),
          workspace: FakeWorkspaceRepository.withWorkspace()
            ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
            ..otherMembers.addAll(others),
        ),
        child: const DeskiloApp(),
      ));
      await frames(tester);
      await openAlertsTab(tester);
    }

    int waiting(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
        .read(myPendingEventCountProvider)
        .requireValue;

    /// Whether [button] cannot be tapped now.
    bool rests(WidgetTester tester, Key button) => switch (tester.widget(find.byKey(button))) {
      ButtonStyleButton(:final onPressed) || IconButton(:final onPressed) => onPressed == null,
      final other => throw StateError('no button: $other'),
    };

    for (final (name, refusal) in [
      ('taken', null),
      ('decided before', const Refusal(code: DkCode.dkd01, message: 'this request is decided')),
    ]) {
      testWidgets('accepted once, the row is gone, DKD01 is no error: $name', (tester) async {
        final repo = _SlowEvents()
          ..refusal = refusal
          ..answer = Completer<void>();
        await open(tester, repo);
        expect(waiting(tester), 1);

        await tester.tap(find.byKey(accept));
        await tester.pump();
        expect(rests(tester, accept), isTrue);
        expect(rests(tester, reject), isTrue);
        await tester.tap(find.byKey(accept), warnIfMissed: false);
        await tester.tap(find.byKey(reject), warnIfMissed: false);

        repo.lists = Completer<void>();
        repo.answer!.complete();
        await frames(tester);
        expect(repo.sent, 1);
        expect(find.byKey(accept), findsNothing, reason: 'the lists are not there yet, the answer is');
        expect(waiting(tester), 0);
        expect(find.textContaining('this request is decided'), findsNothing);
        expect(find.byIcon(Icons.error_outline), findsNothing);

        repo.lists!.complete();
        await frames(tester);
        expect(find.byKey(accept), findsNothing);
      });
    }

    testWidgets('a decision that was not taken keeps its row, says why and reads again', (tester) async {
      final repo = _SlowEvents()..refusal = TimeoutException('no answer');
      await open(tester, repo);
      final before = repo.reads;

      await tester.tap(find.byKey(accept));
      await frames(tester);
      expect(find.byKey(accept), findsOneWidget);
      expect(waiting(tester), 1);
      expect(rests(tester, accept), isFalse);
      expect(repo.reads, greaterThan(before));
      expect(find.byType(SnackBar), findsOneWidget);
      await frames(tester);
    });

    testWidgets('a request that more people decide leaves my pile and then waits for others', (tester) async {
      final repo = _SlowEvents()
        ..policies.add(const ValidationPolicy(
          workspaceId: 'ws-1',
          requiredCount: 2,
          adminsMayValidate: true,
          eligibleAdminIds: [],
          ownerRequired: false,
        ));
      await open(tester, repo, others: [adminMember('member-3')]);

      repo.lists = Completer<void>();
      await tester.tap(find.byKey(accept));
      await frames(tester);
      expect(find.byKey(accept), findsNothing);
      expect(waiting(tester), 0);

      repo.lists!.complete();
      await frames(tester);
      expect(repo.events.single.status, EventStatus.pending);
      expect(find.byKey(accept), findsNothing);
      expect(find.text('Waiting for others (1)'), findsOneWidget);
    });
  });
}

/// Events whose answers the test holds back: [answer] a decision's, [lists] the reads'. [refusal] is what a decision
/// gets instead of being taken.
class _SlowEvents extends FakeEventRepository {
  Completer<void>? answer, lists;
  Exception? refusal;

  /// How many decisions were sent, and how often the events were read.
  int sent = 0, reads = 0;

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    sent++;
    await answer?.future;
    if (refusal case final refusal?) {
      if (refusal is Refusal && refusal.code == DkCode.dkd01) await super.respond(eventId, accept: accept);
      throw refusal;
    }
    await super.respond(eventId, accept: accept);
  }

  @override
  Future<List<WorkspaceEvent>> fetchEvents(String workspaceId, {int limit = 100}) async {
    reads++;
    await lists?.future;
    return super.fetchEvents(workspaceId, limit: limit);
  }
}
