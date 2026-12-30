// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an action on a member does once it is offered, from the sheet of the members' list and from the member's page: its
// command runs once for the right member of the right business, the page follows a role or a status that changes, and a
// booking cap is picked in one dialog.
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/workspace/application/member_admin_commands.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_badge.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/member_surfaces.dart';

/// Writes down every command with the member and the business it was sent for; [refuses] answers each with an error.
class _WrittenDown implements MemberAdminCommands {
  _WrittenDown({this.refuses = false});

  final bool refuses;
  final sent = <String>[];

  @override
  Object? noSuchMethod(Invocation invocation) {
    final name = RegExp('"(.*)"').firstMatch('${invocation.memberName}')!.group(1);
    final said = [...invocation.positionalArguments, ...invocation.namedArguments.values].map(
      (value) => switch (value) {
        Member() => '${value.id}@${value.workspaceId}',
        Enum() => value.name,
        _ => '$value',
      },
    );
    sent.add('$name ${said.join(' ')}');
    return refuses ? Future<void>.error(StateError('refused')) : Future<void>.value();
  }
}

/// The key [action] stands under on [surface].
Finder _action(SurfaceOf surface, String action) => find.byKey(
  ValueKey(
    (surface == SurfaceOf.page ? pageActionKeys : sheetActionKeys).entries.firstWhere((e) => e.value == action).key,
  ),
);

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

void main() {
  /// The action, the member it is tapped for, the choice its dialog takes, and the one command that follows.
  const table = [
    ('approveJoin', SurfaceSubject.pending, null, 'decideJoin member-2@ws-1 true  user-1'),
    ('pauseOrReactivate', SurfaceSubject.paused, null, 'togglePaused member-2@ws-1'),
    ('kioskToggle', SurfaceSubject.active, null, 'toggleKiosk member-2@ws-1'),
    ('kioskSelfRevert', SurfaceSubject.selfKiosk, null, 'revertMyKiosk member-1@ws-1'),
    ('levelPermission', SurfaceSubject.active, null, 'toggleLevelPermission member-2@ws-1'),
    ('coOwnerAppoint', SurfaceSubject.active, 'co-owner-passive', 'setCoOwner member-2@ws-1 passive'),
    ('coOwnerActivate', SurfaceSubject.coOwner, null, 'activateCoOwner member-2@ws-1'),
    ('makeAdminOrMember', SurfaceSubject.active, null, 'requestAdminToggle ws-1 member-2@ws-1'),
    ('overage', SurfaceSubject.active, 'overage-policy-payg', 'setOveragePolicy member-2@ws-1 payg'),
    ('reservationLimit', SurfaceSubject.active, 'member-admin-actions-choice-chip-3', 'setReservationLimit member-2@ws-1 3'),
    ('simultaneousLimit', SurfaceSubject.active, 'simultaneous-2', 'setSimultaneousLimit member-2@ws-1 2'),
  ];

  for (final surface in SurfaceOf.values) {
    testWidgets('each action of the ${surface.name} sends its command once, for this member of this business', (tester) async {
      for (final (action, subject, choice, command) in table) {
        final commands = _WrittenDown();
        await pumpSurface(
          tester,
          surface,
          SurfaceViewer.owner,
          subject,
          off: {if (action == 'makeAdminOrMember') 'roleAssignment'},
          commands: commands,
        );
        await _tap(tester, _action(surface, action));
        if (choice != null) await _tap(tester, find.byKey(ValueKey(choice)));
        expect(commands.sent, [command], reason: action);
      }
    });

    testWidgets('a message and a service from the ${surface.name} are for this member', (tester) async {
      final workspace = await pumpSurface(tester, surface, SurfaceViewer.owner, SurfaceSubject.active);
      final before = workspace.conversations.length;
      await _tap(tester, _action(surface, 'message'));
      expect(workspace.conversations.length, before + 1);

      await pumpSurface(tester, surface, SurfaceViewer.owner, SurfaceSubject.active);
      await _tap(tester, _action(surface, 'service'));
      expect(find.text('Add service for Ana'), findsOneWidget);
    });
  }

  testWidgets('the open page follows a status and a role that change', (tester) async {
    final workspace = await pumpSurface(tester, SurfaceOf.page, SurfaceViewer.owner, SurfaceSubject.active);
    final container = ProviderScope.containerOf(tester.element(find.byType(MemberPage)));
    expect(actionsShown(tester, SurfaceOf.page), containsAll(['badges', 'overage', 'reservationLimit', 'pauseOrReactivate']));

    workspace.otherMembers[0] = workspace.otherMembers[0].copyWith(status: MemberStatus.paused);
    container.invalidate(workspaceMembersProvider);
    await tester.pumpAndSettle();
    expect(actionsShown(tester, SurfaceOf.page), {'subscription', 'pauseOrReactivate', 'email'});

    workspace.otherMembers[0] = workspace.otherMembers[0].copyWith(status: MemberStatus.active);
    workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    container
      ..invalidate(workspaceMembersProvider)
      ..invalidate(myMemberProvider);
    await tester.pumpAndSettle();
    expect(actionsShown(tester, SurfaceOf.page).difference({'email'}), {'message'});
  });

  testWidgets('the sheet reads the role anew each time it opens', (tester) async {
    final workspace = await pumpSurface(tester, SurfaceOf.sheet, SurfaceViewer.owner, SurfaceSubject.active);
    final container = ProviderScope.containerOf(tester.element(find.text('Flo')));
    expect(actionsShown(tester, SurfaceOf.sheet), contains('overage'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    workspace.myMember = workspace.myMember.copyWith(isOwner: false);
    container.invalidate(myMemberProvider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana').first);
    await tester.pumpAndSettle();
    expect(actionsShown(tester, SurfaceOf.sheet), isNot(contains('overage')));
    expect(actionsShown(tester, SurfaceOf.sheet), contains('reservationLimit'));
  });

  for (final (surface, width) in [
    for (final surface in SurfaceOf.values)
      for (final width in [390.0, 1440.0]) (surface, width),
  ]) {
    testWidgets('who manages members pauses and changes a subscription, on the ${surface.name} at ${width.toInt()} px', (
      tester,
    ) async {
      /// Taps [action] for the active member, then [choice] where it asks; the change waits when [confirmed].
      Future<Member> run(String action, {String? choice, required bool confirmed}) async {
        final space = await pumpSurface(tester, surface, SurfaceViewer.manageMembers, SurfaceSubject.active);
        tester.view.physicalSize = Size(width, 3200);
        await tester.pumpAndSettle();
        if (confirmed) {
          space
            ..askStatusChange = ((_, {required before, required after}) => 'waits')
            ..askShareChange = (_, {required before, required after}) => true;
        }
        await _tap(tester, _action(surface, action));
        if (choice != null) {
          await tester.enterText(find.byType(TextField).last, choice);
          await _tap(tester, find.byKey(const ValueKey('member-subscription-action-save')));
        }
        expect(tester.takeException(), isNull);
        expect(
          find.text('Sent for validation — it applies once approved.'),
          confirmed ? findsOneWidget : findsNothing,
          reason: action,
        );
        return space.otherMembers.first;
      }

      expect((await run('pauseOrReactivate', confirmed: false)).status, MemberStatus.paused);
      expect((await run('pauseOrReactivate', confirmed: true)).status, MemberStatus.active);
      expect((await run('subscription', choice: '35', confirmed: false)).subscriptionPct, 35);
      expect((await run('subscription', choice: '35', confirmed: true)).subscriptionPct, isNot(35));
    });
  }

  for (final surface in SurfaceOf.values) {
    testWidgets('with QR badges off the ${surface.name} still shows and takes back a badge, and offers no new one', (
      tester,
    ) async {
      for (final off in [false, true]) {
        final space = await pumpSurface(
          tester,
          surface,
          SurfaceViewer.operateKiosk,
          SurfaceSubject.active,
          off: {if (off) 'qrBadges'},
        );
        space.badges.add(
          MemberBadge(id: 'b1', workspaceId: 'ws-1', memberId: 'member-2', label: 'Key', createdAt: DateTime(2026)),
        );
        await _tap(tester, _action(surface, 'badges'));
        expect(find.byKey(const ValueKey('badge-issue-button')), off ? findsNothing : findsOneWidget);
        await _tap(tester, find.byKey(const ValueKey('badge-manager-dialog-revoke-b1')));
        expect(space.badges.single.isActive, isFalse);
      }
    });
  }

  testWidgets('a viewer with nothing to do for a member is told so', (tester) async {
    await pumpSurface(tester, SurfaceOf.sheet, SurfaceViewer.manageServices, SurfaceSubject.pending);
    expect(actionsShown(tester, SurfaceOf.sheet), isEmpty);
    expect(find.text('There is nothing for you to change on this member.'), findsOneWidget);
  });

  group('the picker of a booking cap', () {
    const range = 'A whole number from 1 to 100.';
    final field = find.byType(TextField);
    final save = find.byKey(const ValueKey('member-admin-actions-save'));

    /// Opens the picker of open reservations on the page of a member who may hold 5; [refuses] for a server that says no.
    Future<_WrittenDown> open(WidgetTester tester, {bool refuses = false}) async {
      final commands = _WrittenDown(refuses: refuses);
      final workspace = await pumpSurface(
        tester,
        SurfaceOf.page,
        SurfaceViewer.owner,
        SurfaceSubject.active,
        commands: commands,
      );
      workspace.otherMembers[0] = workspace.otherMembers[0].copyWith(maxActiveReservations: 5);
      ProviderScope.containerOf(tester.element(find.byType(MemberPage))).invalidate(workspaceMembersProvider);
      await tester.pumpAndSettle();
      await _tap(tester, _action(SurfaceOf.page, 'reservationLimit'));
      return commands;
    }

    testWidgets('marks the current value, and the reset clears it', (tester) async {
      final commands = await open(tester);
      final five = find.byKey(const ValueKey('member-admin-actions-choice-chip-5'));
      expect(tester.widget<ChoiceChip>(five).selected, isTrue);
      await _tap(tester, find.byKey(const ValueKey('member-admin-actions-reservation-limit-none')));
      expect(commands.sent, ['setReservationLimit member-2@ws-1 null']);
    });

    testWidgets('a number that cannot be used is told at the field; another one is sent', (tester) async {
      final commands = await open(tester);
      for (final text in ['', '0', '101', 'two']) {
        await tester.enterText(field, text);
        await tester.pumpAndSettle();
        expect(find.text(range), findsNothing, reason: 'typing clears the problem');
        await _tap(tester, save);
        expect(find.text(range), findsOneWidget, reason: '"$text"');
      }
      expect(commands.sent, isEmpty);
      await tester.enterText(field, '7');
      await _tap(tester, save);
      expect(field, findsNothing);
      expect(commands.sent, ['setReservationLimit member-2@ws-1 7']);
    });

    testWidgets('cancel and the value it already has send nothing', (tester) async {
      final commands = await open(tester);
      await _tap(tester, find.byKey(const ValueKey('member-admin-actions-cancel')));
      await _tap(tester, _action(SurfaceOf.page, 'reservationLimit'));
      await _tap(tester, find.byKey(const ValueKey('member-admin-actions-choice-chip-5')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(commands.sent, isEmpty);
    });

    testWidgets('a save the server refuses is told, and the old value stays', (tester) async {
      final commands = await open(tester, refuses: true);
      await _tap(tester, find.byKey(const ValueKey('member-admin-actions-choice-chip-2')));
      expect(commands.sent, hasLength(1));
      expect(find.byType(SnackBar), findsOneWidget);
      final row = tester.widget<ListTile>(_action(SurfaceOf.page, 'reservationLimit'));
      expect((row.subtitle! as Text).data, '5');
    });
  });
}
