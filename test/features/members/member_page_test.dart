// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — one page per member: identity and presence spelled out, the
// "right now" sentence and the upcoming list, quick actions by right,
// the admin controls grouped with their current values, and the
// directory row leading there when the flag is on.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/ui/kit/skeleton.dart';
import 'package:deskilo/features/members/presentation/member_profile_link.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/members/presentation/widgets/member_page_skeleton.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Member _member(
  int n, {
  MemberStatus status = MemberStatus.active,
  bool isAdmin = false,
  bool isOwner = false,
  DateTime? joinedAt,
}) =>
    Member(
      id: 'member-$n',
      workspaceId: 'ws-1',
      userId: 'user-$n',
      isAdmin: isAdmin,
      isOwner: isOwner,
      status: status,
      joinedAt: joinedAt,
    );

/// Me (member-1) as the OWNER unless [viewerOwner] is false; Anna
/// (owner, checked in at A1 now), Ben (online, WhatsApp, a status line,
/// one booking next Tuesday), Cara (never seen), Dora (seen two hours
/// ago, upcoming booking).
({
  FakeWorkspaceRepository workspace,
  FakeReservationRepository reservations,
  FakeFloorPlanRepository floorPlan,
  FakeProfileRepository profile,
}) _seed({bool viewerOwner = true, Map<String, dynamic> flags = const {}}) {
  final now = kTestNow;
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
    ..myMember = _member(1, isOwner: viewerOwner, isAdmin: viewerOwner)
    ..otherMembers.addAll([
      _member(2, isOwner: true),
      _member(3, joinedAt: DateTime.utc(2026, 5, 12)),
      _member(4),
      _member(5),
    ])
    ..memberNames = {
      'member-1': 'Flo',
      'member-2': 'Anna',
      'member-3': 'Ben',
      'member-4': 'Cara',
      'member-5': 'Dora',
    }
    ..memberEmails = {
      'member-3': 'ben@example.org',
    };
  final floorPlan = FakeFloorPlanRepository()..seedSmallPlan();
  final seatId = floorPlan.seats.single.id; // named 'A1'
  final tuesday = now.add(Duration(
      days: ((DateTime.tuesday - now.weekday + 7) % 7) == 0
          ? 7
          : (DateTime.tuesday - now.weekday + 7) % 7));
  final reservations = FakeReservationRepository()
    ..reservations.addAll([
      Reservation(
        id: 'res-anna',
        workspaceId: 'ws-1',
        seatId: seatId,
        memberId: 'member-2',
        startsAt: now.subtract(const Duration(hours: 1)),
        endsAt: now.add(const Duration(hours: 1)),
        status: ReservationStatus.checkedIn,
        checkedInAt: now.subtract(const Duration(hours: 1)),
      ),
      Reservation(
        id: 'res-ben',
        workspaceId: 'ws-1',
        seatId: seatId,
        memberId: 'member-3',
        startsAt: DateTime(tuesday.year, tuesday.month, tuesday.day, 9),
        endsAt: DateTime(tuesday.year, tuesday.month, tuesday.day, 11),
        status: ReservationStatus.reserved,
      ),
    ]);
  final profile = FakeProfileRepository(profiles: [
    Profile(id: 'user-1', displayName: 'Flo', lastSeenAt: now),
    Profile(id: 'user-2', displayName: 'Anna', lastSeenAt: now),
    Profile(
      id: 'user-3',
      displayName: 'Ben',
      whatsapp: '+491701234567',
      statusText: 'In a call · back at 14:00',
      lastSeenAt: now.subtract(const Duration(minutes: 1)),
    ),
    const Profile(id: 'user-4', displayName: 'Cara', neverSeen: true),
    Profile(
      id: 'user-5',
      displayName: 'Dora',
      lastSeenAt: now.subtract(const Duration(hours: 2, minutes: 5)),
    ),
  ]);
  return (
    workspace: workspace,
    reservations: reservations,
    floorPlan: floorPlan,
    profile: profile,
  );
}

/// Pumps the page of [memberId] over [_seed]; [more] are bookings added to
/// the seeded ones.
Future<FakeProfileRepository> _pumpPage(
  WidgetTester tester,
  String memberId, {
  bool viewerOwner = true,
  Map<String, dynamic> flags = const {},
  int share = 100,
  List<Reservation> more = const [],
}) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = _seed(viewerOwner: viewerOwner, flags: flags);
  s.reservations.reservations.addAll(more);
  final others = s.workspace.otherMembers;
  for (final (i, m) in others.indexed) {
    others[i] = m.copyWith(subscriptionPct: share);
  }
  await pumpApp(tester, MemberPage(memberId: memberId), overrides: standardTestOverrides(timeZoneMode: TimeZoneMode.device, 
        workspace: s.workspace,
        reservations: s.reservations,
        floorPlan: s.floorPlan,
        profile: s.profile,
      ));
  await tester.pumpAndSettle();
  return s.profile;
}

String _subtitle(WidgetTester tester, String key) =>
    (tester.widget<ListTile>(find.byKey(ValueKey(key))).subtitle as Text)
        .data!;

/// A booking of Cara (member-4) that starts [from] and ends [to] after now.
Reservation _ofCara(
  String id,
  Duration from,
  Duration to, {
  ReservationStatus status = ReservationStatus.reserved,
}) => Reservation(
  id: id,
  workspaceId: 'ws-1',
  seatId: 'seat-of-cara',
  memberId: 'member-4',
  startsAt: kTestNow.add(from),
  endsAt: kTestNow.add(to),
  status: status,
);

void main() {
  testWidgets('a cancelled booking is not shown under right now', (tester) async {
    await _pumpPage(tester, 'member-4', more: [
      for (final status in [
        ReservationStatus.cancelled,
        ReservationStatus.released,
        ReservationStatus.completed,
      ])
        _ofCara('res-${status.name}', const Duration(minutes: -40),
            const Duration(hours: 2), status: status),
    ]);
    expect(find.text('No upcoming reservations'), findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-reservation-res-cancelled')), findsNothing);
    expect(find.byKey(const ValueKey('member-page-reservation-res-released')), findsNothing);
    expect(find.byKey(const ValueKey('member-page-reservation-res-completed')), findsNothing);
  });

  testWidgets('the sentence about the next booking and the list under it come '
      'from the same bookings', (tester) async {
    // Past the directory's two weeks, but in the months the page has read.
    await _pumpPage(tester, 'member-4', more: [
      _ofCara('res-far', const Duration(days: 15), const Duration(days: 15, hours: 2)),
      _ofCara('res-off', const Duration(days: 1), const Duration(days: 1, hours: 2),
          status: ReservationStatus.cancelled),
    ]);
    expect(find.text('No upcoming reservations'), findsNothing);
    expect(find.textContaining('Next: '), findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-reservation-res-far')), findsNothing,
        reason: 'the sentence has it already');
    expect(find.byKey(const ValueKey('member-page-reservation-res-off')), findsNothing);
  });

  testWidgets('the count of all bookings leaves out the cancelled ones', (tester) async {
    await _pumpPage(tester, 'member-4', more: [
      for (var hour = 1; hour <= 5; hour++)
        _ofCara('res-$hour', Duration(hours: hour), Duration(hours: hour + 1)),
      _ofCara('res-off', const Duration(hours: 7), const Duration(hours: 8),
          status: ReservationStatus.cancelled),
    ]);
    expect(find.text('All bookings (5 upcoming)'), findsOneWidget);
  });

  group('while the person is read, a skeleton stands for them', () {
    /// The answered reads and the frames that show them.
    Future<void> frames(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// Pumps Cara's page over names answered by [read], under reduced motion.
    Future<void> pumpOver(
      WidgetTester tester,
      Future<Map<String, String>> Function() read,
    ) async {
      final s = _seed();
      await pumpApp(
        tester,
        const MediaQuery(
          data: MediaQueryData(size: Size(800, 600), disableAnimations: true),
          child: MemberPage(memberId: 'member-4'),
        ),
        overrides: [
          ...standardTestOverrides(
            timeZoneMode: TimeZoneMode.device,
            workspace: s.workspace,
            reservations: s.reservations,
            floorPlan: s.floorPlan,
            profile: s.profile,
          ),
          memberNamesProvider.overrideWith((ref) => read()),
        ],
      );
      await frames(tester);
    }

    /// The skeleton is there, with no picture, no title and no empty text.
    void expectSkeleton(WidgetTester tester) {
      expect(find.byType(MemberPageSkeleton), findsOneWidget);
      expect(find.bySemanticsLabel('Loading the person…'), findsOneWidget);
      expect(find.byType(CircleAvatar), findsNothing);
      expect(find.byKey(const ValueKey('member-page-header')), findsNothing);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byType(SkeletonLine)),
        findsOneWidget,
      );
      expect(find.text(''), findsNothing);
      expect(tester.hasRunningAnimations, isFalse, reason: 'it stands still');
    }

    testWidgets('until the name is read', (tester) async {
      final names = Completer<Map<String, String>>();
      await pumpOver(tester, () => names.future);
      expectSkeleton(tester);

      names.complete({'member-4': 'Cara'});
      await frames(tester);
      expect(find.byType(MemberPageSkeleton), findsNothing);
      expect(find.text('Cara'), findsNWidgets(2), reason: 'the title and the card');
    });

    testWidgets('right after a new profile was saved, when the names read '
        'before do not have it', (tester) async {
      final again = Completer<Map<String, String>>();
      final reads = [
        Future.value({'member-3': 'Ben'}),
        again.future,
      ];
      await pumpOver(tester, () => reads.removeAt(0));
      final page = tester.element(find.byType(MemberPage));
      ProviderScope.containerOf(page).invalidate(memberNamesProvider);
      await frames(tester);
      expectSkeleton(tester);

      again.complete({'member-3': 'Ben', 'member-4': 'Cara'});
      await frames(tester);
      expect(find.text('Cara'), findsNWidgets(2));
    });

    testWidgets('a name that is missing for good is said in a word', (tester) async {
      await pumpOver(tester, () async => const {});
      expect(find.byType(MemberPageSkeleton), findsNothing);
      expect(find.byKey(const ValueKey('member-page-header')), findsOneWidget);
      expect(find.text('Member'), findsWidgets);
      expect(find.text(''), findsNothing);
    });
  });

  testWidgets('a person without a plan has no row for its share',
      (tester) async {
    await _pumpPage(tester, 'member-3');
    expect(find.text('Plan 100%'), findsOneWidget);

    await _pumpPage(tester, 'member-3', share: 0);
    expect(find.textContaining('Plan 0'), findsNothing);
    expect(find.text('No subscription'), findsOneWidget,
        reason: 'where a plan is given, the page still says there is none');
  });

  testWidgets('profile sections reach the bottom payment terms and return to the profile', (tester) async {
    await _pumpPage(tester, 'member-3', flags: const {'roleAssignment': true, 'memberPaymentTerms': true});
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    final navigation = find.byKey(const ValueKey('member-section-navigation'));
    final shortcuts = tester.widgetList<TextButton>(find.descendant(of: navigation, matching: find.byType(TextButton)));
    expect(shortcuts.map((w) => (w.key! as ValueKey<String>).value),
        ['member-section-profile', 'member-section-roles', 'member-section-manage', 'member-section-payment-terms']);
    expect(tester.getTopLeft(find.byKey(const ValueKey('payment-terms-card'))).dy,
        greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('member-page-badges'))).dy));
    await tester.tap(find.byKey(const ValueKey('member-section-payment-terms')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-terms-edit')).hitTestable(), findsOneWidget);
    expect(navigation.hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-section-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-page-header')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('section shortcuts respect the member feature and permission gates', (tester) async {
    await _pumpPage(tester, 'member-3', viewerOwner: false,
        flags: const {'roleAssignment': false, 'memberPaymentTerms': false});
    expect(find.byKey(const ValueKey('member-section-roles')), findsNothing);
    expect(find.byKey(const ValueKey('member-section-manage')), findsNothing);
    expect(find.byKey(const ValueKey('member-section-payment-terms')), findsNothing);
    expect(find.byKey(const ValueKey('member-section-profile')), findsOneWidget);
  });

  testWidgets('the header says who they are and when they were last seen '
      '— in words, not a bare number', (tester) async {
    await _pumpPage(tester, 'member-5');
    expect(find.byKey(const ValueKey('member-page-header')), findsOneWidget);
    expect(find.text('Dora'), findsWidgets);
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('member-page-presence')))
            .data,
        'Seen 2 hours ago');

    await _pumpPage(tester, 'member-3');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('member-page-presence')))
            .data,
        'Online');
    expect(find.byKey(const ValueKey('member-page-status-text')),
        findsOneWidget);
    expect(find.textContaining('Member since'), findsOneWidget);

    await _pumpPage(tester, 'member-4');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('member-page-presence')))
            .data,
        'Not seen yet');
    expect(find.byKey(const ValueKey('member-page-since')), findsNothing);

    await _pumpPage(tester, 'member-2');
    // #2085 — the header says it at a glance; the Roles card says it again
    // where roles are given, so the header is asked on its own.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('member-page-header')),
            matching: find.text('Owner')),
        findsOneWidget);
  });

  testWidgets('"Right now" is one sentence: checked in with the seat and '
      'the time, or the next booking; tapping opens the reservation',
      (tester) async {
    await _pumpPage(tester, 'member-2');
    expect(find.textContaining('Checked in · A1 · since'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-page-now-line')));
    await tester.pumpAndSettle();
    expect(find.byType(ReservationDetailSheet), findsOneWidget);

    await _pumpPage(tester, 'member-3');
    expect(find.textContaining('Next: '), findsOneWidget);
    expect(find.textContaining('09:00 · A1'), findsOneWidget);

    await _pumpPage(tester, 'member-4');
    expect(find.text('No upcoming reservations'), findsOneWidget);
  });

  testWidgets('quick actions follow the viewer\'s rights: an admin sees '
      'e-mail and the agreement, a plain member neither', (tester) async {
    await _pumpPage(tester, 'member-3');
    expect(find.byKey(const ValueKey('member-page-action-email')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-action-wa')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-action-message')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-manage')), findsOneWidget);

    await _pumpPage(tester, 'member-3', viewerOwner: false);
    expect(find.byKey(const ValueKey('member-page-action-email')),
        findsNothing);
    expect(find.byKey(const ValueKey('member-page-manage')), findsNothing);
    expect(find.byKey(const ValueKey('member-page-action-wa')),
        findsOneWidget);
  });

  testWidgets('the Manage rows carry their CURRENT value, and a change '
      'shows on the row at once', (tester) async {
    // #2085 — the single Administrator row is the flag-off shape; with
    // roleAssignment the Roles card replaces it (member_roles_card_test).
    await _pumpPage(tester, 'member-3',
        flags: const {'levelBooking': true, 'roleAssignment': false});
    expect(_subtitle(tester, 'member-page-reservation-limit'), 'No limit');
    expect(_subtitle(tester, 'member-page-simultaneous'),
        'Workspace default (1)');
    expect(_subtitle(tester, 'member-page-subscription'), '100%');
    expect(_subtitle(tester, 'member-page-overage'), 'Block further booking');
    expect(_subtitle(tester, 'member-page-role'), 'Member');
    expect(_subtitle(tester, 'member-page-pause'), 'Active');

    await tester.ensureVisible(
        find.byKey(const ValueKey('member-page-simultaneous')));
    await tester.tap(find.byKey(const ValueKey('member-page-simultaneous')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('simultaneous-3')));
    await tester.pumpAndSettle();
    expect(_subtitle(tester, 'member-page-simultaneous'), '3');

    // The whole-level right is a switch that flips through the RPC.
    await tester.ensureVisible(find.byKey(const ValueKey('member-page-level')));
    expect(
        tester
            .widget<SwitchListTile>(
                find.byKey(const ValueKey('member-page-level')))
            .value,
        isFalse);
    await tester.tap(find.byKey(const ValueKey('member-page-level')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<SwitchListTile>(
                find.byKey(const ValueKey('member-page-level')))
            .value,
        isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('member-page-pause')));
    await tester.tap(find.byKey(const ValueKey('member-page-pause')));
    await tester.pumpAndSettle();
    expect(_subtitle(tester, 'member-page-pause'), 'Paused');
  });

  Future<void> openDoraFromDirectory(WidgetTester tester, {required bool on}) async {
    final s = _seed(viewerOwner: false, flags: {'memberPage': on});
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(timeZoneMode: TimeZoneMode.device, 
          workspace: s.workspace,
          reservations: s.reservations,
          floorPlan: s.floorPlan,
          profile: s.profile,
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    // The directory, the way its own tests reach it: the Members
    // destination of the bottom bar (#1307).
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dora'));
    await tester.pumpAndSettle();
  }

  testWidgets('chat on WhatsApp on the page of a member shows what goes along first, without a quotation', (tester) async {
    await _pumpPage(tester, 'member-3');
    await tester.tap(find.byKey(const ValueKey('member-page-action-wa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whatsapp-handover-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('whatsapp-handover-count')), findsNothing);
  });

  testWidgets('chat on WhatsApp asks the server first: the number it has now, or a sentence and no sheet', (tester) async {
    final server = await _pumpPage(tester, 'member-3');
    void numberIs(String number) {
      final ben = server.profiles.indexWhere((p) => p.id == 'user-3');
      server.profiles[ben] = server.profiles[ben].copyWith(whatsapp: number);
    }

    numberIs('+491709999999');
    await tester.tap(find.byKey(const ValueKey('member-page-action-wa')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('whatsapp-handover-to'))).data, contains('9999'));
    Navigator.of(tester.element(find.byKey(const ValueKey('whatsapp-handover-sheet')))).pop();
    await tester.pumpAndSettle();
    numberIs('');
    await tester.tap(find.byKey(const ValueKey('member-page-action-wa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whatsapp-handover-sheet')), findsNothing);
    expect(find.text('There is no WhatsApp number to use here any more.'), findsOneWidget);
  });

  testWidgets('the short profile offers no WhatsApp where the business switched it off', (tester) async {
    for (final on in [true, false]) {
      final s = _seed(flags: {'memberPage': false, 'whatsappIntegration': on});
      await pumpApp(
        tester,
        Consumer(builder: (context, ref, _) {
          // The short profile shows what is known already, as on the pages that open it.
          ref
            ..watch(memberProfilesProvider)
            ..watch(workspaceMembersProvider);
          return TextButton(onPressed: () => openMemberProfile(context, ref, memberId: 'member-3'), child: const Text('profile'));
        }),
        overrides: standardTestOverrides(
            workspace: s.workspace, reservations: s.reservations, floorPlan: s.floorPlan, profile: s.profile),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('profile'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('directory-contact-close')), findsOneWidget);
      expect(find.byKey(const ValueKey('directory-sheet-wa-member-3')), on ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the directory row opens the PAGE when the flag is on',
      (tester) async {
    await openDoraFromDirectory(tester, on: true);
    expect(find.byKey(const ValueKey('member-page')), findsOneWidget);
    expect(find.text('Seen 2 hours ago'), findsOneWidget);
  });

  testWidgets('with the flag off the row keeps the profile sheet',
      (tester) async {
    await openDoraFromDirectory(tester, on: false);
    expect(find.byKey(const ValueKey('member-page')), findsNothing);
    expect(find.byKey(const ValueKey('directory-sheet-status-member-5')),
        findsOneWidget);
  });

  testWidgets('#985 — the VAT treatment row rides its flag, and a choice '
      'lands on the member at once', (tester) async {
    await _pumpPage(tester, 'member-3');
    expect(find.byKey(const ValueKey('member-page-vat-treatment')),
        findsNothing);

    await _pumpPage(tester, 'member-3',
        flags: const {'vatCounterparty': true});
    await tester.ensureVisible(
        find.byKey(const ValueKey('member-page-vat-treatment')));
    expect(_subtitle(tester, 'member-page-vat-treatment'), 'Automatic');
    await tester.tap(find.byKey(const ValueKey('member-page-vat-treatment')));
    await tester.pumpAndSettle();
    // #2354 — the dialog says what the treatment does to each kind of
    // line, from the same rule the server applies.
    expect(find.text('Desk, office, room: Domestic VAT'), findsOneWidget);
    expect(find.text('General services: Reverse charge'), findsOneWidget);
    await tester.tap(find.byKey(const Key('vat-treatment-reverse_charge')));
    await tester.pumpAndSettle();
    expect(find.text('Desk, office, room: Reverse charge'), findsOneWidget);
    expect(find.byKey(const Key('vat-treatment-reverse-charge-hint')),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('vat-treatment-exempt')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('vat-treatment-reason')), 'Exonération art. 261');
    await tester.tap(find.byKey(const Key('vat-treatment-save')));
    await tester.pumpAndSettle();
    expect(_subtitle(tester, 'member-page-vat-treatment'), 'Exempt buyer');
  });

  testWidgets('#2354 — the VIES check rides its flag and says what VIES '
      'answered', (tester) async {
    await _pumpPage(tester, 'member-3',
        flags: const {'invoicing': true, 'viesVerification': false});
    expect(find.byKey(const ValueKey('member-page-vies-check')), findsNothing);

    await _pumpPage(tester, 'member-3', flags: const {'invoicing': true});
    final tile = find.byKey(const ValueKey('member-page-vies-check'));
    await tester.ensureVisible(tile);
    expect(_subtitle(tester, 'member-page-vies-check'), 'Not checked');
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vies-check-now')));
    await tester.pumpAndSettle();
    // The demo never reaches VIES: an outage, never a silent "valid".
    expect(_subtitle(tester, 'member-page-vies-check'),
        startsWith('VIES did not answer'));
  });

  testWidgets('#1916 — the customer capacity is stated per member, by '
      'whoever issues invoices, and lands on the member at once',
      (tester) async {
    await _pumpPage(tester, 'member-3', flags: const {'invoicing': true});
    final tile = find.byKey(const ValueKey('member-page-customer-capacity'));
    await tester.ensureVisible(tile);
    expect(_subtitle(tester, 'member-page-customer-capacity'), 'Not stated');
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('customer-capacity-consumer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('customer-capacity-save')));
    await tester.pumpAndSettle();
    expect(_subtitle(tester, 'member-page-customer-capacity'), 'Consumer');

    await _pumpPage(tester, 'member-3',
        viewerOwner: false, flags: const {'invoicing': true});
    expect(tile, findsNothing, reason: 'a plain member states nothing');
  });

  // #1187 — the quick actions were a Wrap of buttons each sized to its
  // own label: three rows, three widths, a ragged right edge. Two equal
  // columns read as a group; a lone last button spans both rather than
  // sitting half-width beside nothing.
  testWidgets('the quick actions form a grid, not a ragged wrap',
      (tester) async {
    await _pumpPage(tester, 'member-3');
    final grid = find.byKey(const ValueKey('member-page-actions'));
    await tester.ensureVisible(grid);
    await tester.pumpAndSettle();

    final cells = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('member-page-cell-'));
    expect(cells, findsWidgets);
    final widths = <double>{
      for (final cell in tester.widgetList<SizedBox>(cells))
        cell.width!.roundToDouble(),
    };
    expect(widths.length, lessThanOrEqualTo(2),
        reason: 'a column width and, for an odd last button, the full '
            'width — never one width per label');

    final row = tester.getSize(grid).width;
    expect(widths.every((w) => w > row / 3), isTrue,
        reason: 'every action fills its column rather than shrinking to '
            'its own text');
  });
}
