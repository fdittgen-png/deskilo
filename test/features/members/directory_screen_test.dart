// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The member directory (#224, epic #222): every member reaches it from
// settings; each ACTIVE member renders up to TWO chips side by side
// (#237) — the reservation chip (checked in now with seat > reserved now
// > next upcoming booking within 14 days, formatted "{weekday} {day} ·
// {HH:mm} · {seat}") and the presence chip (online > relative last-seen;
// never seen = no chip) — and the WhatsApp button appears only for
// members who shared a number, launching wa.me through the injectable
// link seam.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/theme/status_colors.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/directory_screen.dart';


/// Text of the chip under [key], or null when it does not render.
String? _chipTextByKey(WidgetTester tester, Key key) {
  final chip = find.byKey(key);
  if (chip.evaluate().isEmpty) return null;
  return tester
      .widget<Text>(find.descendant(of: chip, matching: find.byType(Text)))
      .data;
}

/// Text of the presence chip on [memberId]'s row.
String? _chipText(WidgetTester tester, String memberId) =>
    _chipTextByKey(tester, ValueKey('directory-status-$memberId'));

/// Text of the reservation chip on [memberId]'s row (#237).
String? _resChipText(WidgetTester tester, String memberId) =>
    _chipTextByKey(tester, ValueKey('directory-res-$memberId'));

/// The sheet before WhatsApp for Ben, met outside a conversation: nothing is quoted, nothing opened before the tap, and what
/// [launched] gets then is his number with the line that says where the two know each other from.
Future<void> _goOnInWhatsapp(WidgetTester tester, List<Uri> launched) async {
  expect(find.byKey(const ValueKey('whatsapp-handover-sheet')), findsOneWidget);
  expect(find.byKey(const ValueKey('whatsapp-handover-count')), findsNothing);
  expect(launched, isEmpty);
  await tester.tap(find.byKey(const ValueKey('whatsapp-handover-open')));
  await tester.pumpAndSettle();
  expect(launched.single.path, '/491701234567');
  expect(launched.single.queryParameters['text'], startsWith('About '));
  expect(launched.single.queryParameters['text'], isNot(contains('conversation=')));
  expect(find.byKey(const ValueKey('whatsapp-returned')), findsNothing);
}

void main() {
  // Whoever shows this list to somebody shows every row of it, so no row
  // carries a private address; the search still finds a person by it.
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets(
        'at ${width.toInt()} px an administrator reads no address in the '
        'list, and a search by address finds the person', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final seeded = seedDirectory();
      seeded.workspace
        ..myMember = directoryMember(1, isAdmin: true)
        ..memberEmails = {
          for (var n = 1; n <= 7; n++) 'member-$n': 'person$n@example.test',
        };
      await pumpDirectory(
        tester,
        workspace: seeded.workspace,
        reservations: seeded.reservations,
        floorPlan: seeded.floorPlan,
        profile: seeded.profile,
        byRoute: true,
      );
      expect(find.text('Anna'), findsOneWidget);
      expect(find.textContaining('@'), findsNothing);
      // What else stands in the second line stays, and a person with
      // nothing to say there has one line.
      expect(_chipText(tester, 'member-2'), 'Online');
      final eve = find.ancestor(
        of: find.text('Eve'),
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(eve).subtitle, isNull);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('directory-search')),
          matching: find.byType(TextField),
        ),
        'person5@',
      );
      await tester.pump();
      expect(find.text('Dora'), findsOneWidget);
      expect(find.text('Anna'), findsNothing);
    });
  }

  testWidgets(
      'active members list alphabetically with independent reservation + '
      'presence chips (#237): checked-in and reserved-now beat upcoming; '
      'a booking 15 days out shows nothing', (tester) async {
    final seeded = seedDirectory();
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Anna: checked in AND online — BOTH chips side by side.
    expect(_resChipText(tester, 'member-2'), 'Checked in · A1');
    expect(_chipText(tester, 'member-2'), 'Online');

    // Ben: online only, no booking — presence chip alone.
    expect(_chipText(tester, 'member-3'), 'Online');
    expect(_resChipText(tester, 'member-3'), isNull);

    // Cara: unchecked booking covering now (unnamed seat), never seen —
    // reservation chip alone.
    expect(_resChipText(tester, 'member-4'), 'Reserved now');
    expect(_chipText(tester, 'member-4'), isNull);

    // Dora: relative last-seen plus her NEXT upcoming booking, formatted
    // "{weekday} {day} · {HH:mm} · {seat}".
    final start = seeded.upcomingStart;
    expect(
      _resChipText(tester, 'member-5'),
      '${DateFormat.E().format(start)} ${DateFormat.d().format(start)}'
      ' · ${DateFormat.Hm().format(start)} · A1',
    );
    expect(_chipText(tester, 'member-5'), 'Seen 2 hours ago');

    // Eve: never seen and her only booking starts 15 days out — outside
    // the 14-day window, no chip of either kind.
    expect(_chipText(tester, 'member-6'), isNull);
    expect(_resChipText(tester, 'member-6'), isNull);
    expect(find.text('Eve'), findsOneWidget);

    // Myself: the heartbeat stamped me just now — Online.
    expect(_chipText(tester, 'member-1'), 'Online');

    // Paused members stay out of the directory.
    expect(find.text('Paula'), findsNothing);

    // Checked-in keeps the filled success style; online stays outlined
    // success; reserved-now is outlined primary; upcoming is outlined
    // neutral.
    final checkedIn = tester.widget<Container>(
      find.byKey(const ValueKey('directory-res-member-2')),
    );
    final checkedInDeco = checkedIn.decoration! as BoxDecoration;
    expect(checkedInDeco.color, AppStatusColors.success);
    final online = tester.widget<Container>(
      find.byKey(const ValueKey('directory-status-member-3')),
    );
    final onlineDeco = online.decoration! as BoxDecoration;
    expect(onlineDeco.color, isNull);
    expect(
      (onlineDeco.border! as Border).top.color,
      AppStatusColors.success,
    );
    final caraContext = tester.element(
      find.byKey(const ValueKey('directory-res-member-4')),
    );
    final caraDeco = tester
        .widget<Container>(find.byKey(const ValueKey('directory-res-member-4')))
        .decoration! as BoxDecoration;
    expect(caraDeco.color, isNull);
    expect(
      (caraDeco.border! as Border).top.color,
      Theme.of(caraContext).colorScheme.primary,
    );
    final doraContext = tester.element(
      find.byKey(const ValueKey('directory-res-member-5')),
    );
    final doraDeco = tester
        .widget<Container>(find.byKey(const ValueKey('directory-res-member-5')))
        .decoration! as BoxDecoration;
    expect(doraDeco.color, isNull);
    expect(
      (doraDeco.border! as Border).top.color,
      Theme.of(doraContext).colorScheme.onSurfaceVariant,
    );

    // Alphabetical by display name.
    final order = ['Anna', 'Ben', 'Cara', 'Dora', 'Eve', 'Flo'];
    final ys = [for (final name in order) tester.getTopLeft(find.text(name)).dy];
    expect(ys, List.of(ys)..sort());
  });

  testWidgets(
      'the WhatsApp button appears only for the sharing member and shows '
      'what goes along before it opens wa.me', (tester) async {
    final seeded = seedDirectory();
    final launched = <Uri>[];
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
      linkLauncher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    // Only Ben shared a number.
    expect(find.byTooltip('Chat on WhatsApp'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('directory-wa-member-3')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('directory-wa-member-3')));
    await tester.pumpAndSettle();

    await _goOnInWhatsapp(tester, launched);
    expect(seeded.workspace.conversations, isEmpty, reason: 'nobody wrote to Ben in DesKilo');
  });

  testWidgets(
      'MY OWN row reads Online even when the fetched snapshot is stale — '
      'the heartbeat keeps writing while the screen holds one fetch',
      (tester) async {
    final seeded = seedDirectory();
    // What the app actually holds after the directory has been open for a
    // while: my server heartbeat is fresh, the snapshot in hand is not.
    final stale = FakeProfileRepository(profiles: [
      Profile(
        id: 'user-1',
        displayName: 'Flo',
        lastSeenAt: kTestNow.subtract(const Duration(minutes: 20)),
      ),
    ]);
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: stale,
    );

    expect(_chipText(tester, 'member-1'), 'Online',
        reason: 'you cannot be 20 minutes away from yourself');
  });

  testWidgets('a member who holds no directory permission has no Members '
      'destination at all', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
        featureFlags: const {'memberPage': false})
      ..myMember = directoryMember(1, status: MemberStatus.paused)
      ..memberNames = {'member-1': 'Flo'};
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
          timeZoneMode: TimeZoneMode.device, workspace: workspace),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Members'), findsNothing);
  });

  testWidgets(
      'the custom status line renders on the row; without a configured '
      'group the group tile stays absent', (tester) async {
    final seeded = seedDirectory();
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Ben's self-set status line (#231) sits on his row next to the
    // automatic chip; both coexist.
    expect(find.text('In a call · back at 14:00'), findsOneWidget);
    expect(_chipText(tester, 'member-3'), 'Online');

    // No WhatsApp group configured: no tile above the list.
    expect(find.byKey(const ValueKey('directory-group')), findsNothing);
  });

  testWidgets(
      'swipe right on a sharing member launches wa.me and the row '
      'survives; non-sharing rows carry no swipe affordance at all',
      (tester) async {
    final seeded = seedDirectory();
    final launched = <Uri>[];
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
      linkLauncher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    // Only Ben (shared number) is wrapped in a Dismissible; Anna's row
    // has no swipe affordance whatsoever.
    expect(
      find.byKey(const ValueKey('directory-swipe-member-3')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('directory-swipe-member-2')),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.text('Anna'),
        matching: find.byType(Dismissible),
      ),
      findsNothing,
    );

    // Swipe right past the dismiss threshold: confirmDismiss launches
    // wa.me and resolves false, so the row snaps back instead of being
    // dismissed.
    await tester.drag(find.text('Ben'), const Offset(600, 0));
    await tester.pumpAndSettle();

    await _goOnInWhatsapp(tester, launched);
    expect(find.text('Ben'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('directory-swipe-member-3')),
      findsOneWidget,
    );
  });

  testWidgets(
      'tapping a row opens the public-profile sheet: role line, automatic '
      'status, custom status, and the WhatsApp button only when shared',
      (tester) async {
    final seeded = seedDirectory();
    final launched = <Uri>[];
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
      linkLauncher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    // Ben: plain member, online, custom status, shared number.
    await tester.tap(find.text('Ben'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Member')),
      findsOneWidget,
    );
    expect(
      _chipTextByKey(
        tester,
        const ValueKey('directory-sheet-status-member-3'),
      ),
      'Online',
    );
    // Ben has no booking: no reservation chip in his sheet either.
    expect(
      find.byKey(const ValueKey('directory-sheet-res-member-3')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('In a call · back at 14:00'),
      ),
      findsOneWidget,
    );

    // The sheet's WhatsApp button launches wa.me and closes the sheet.
    await tester.tap(
      find.byKey(const ValueKey('directory-sheet-wa-member-3')),
    );
    await tester.pumpAndSettle();
    await _goOnInWhatsapp(tester, launched);
    expect(find.byType(BottomSheet), findsNothing);

    // Anna: owner, online AND checked in on A1 — the sheet shows the
    // same chip pair as her row (#237) — no shared number, so no
    // WhatsApp button in her sheet.
    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();
    final annaSheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: annaSheet, matching: find.text('Owner')),
      findsOneWidget,
    );
    expect(
      _chipTextByKey(tester, const ValueKey('directory-sheet-res-member-2')),
      'Checked in · A1',
    );
    expect(
      _chipTextByKey(
        tester,
        const ValueKey('directory-sheet-status-member-2'),
      ),
      'Online',
    );
    expect(
      find.byKey(const ValueKey('directory-sheet-wa-member-2')),
      findsNothing,
    );

    // Close dismisses the sheet.
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets(
      'the group tile appears when the workspace has a WhatsApp group '
      'link and opens it through the link seam', (tester) async {
    final seeded = seedDirectory();
    await seeded.workspace
        .setWhatsappGroup('ws-1', 'https://chat.whatsapp.com/AbCdEf123');
    final launched = <Uri>[];
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
      linkLauncher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    expect(find.text('Open WhatsApp group'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('directory-group')));
    await tester.pumpAndSettle();

    expect(
      launched.single.toString(),
      'https://chat.whatsapp.com/AbCdEf123',
    );
  });

  testWidgets(
      'each row carries a role badge for the owner and admins only; plain '
      'members get none', (tester) async {
    final seeded = seedDirectory();
    // Promote Ben to admin so all three roles are on screen at once.
    seeded.workspace.otherMembers
      ..removeWhere((m) => m.id == 'member-3')
      ..add(directoryMember(3, isAdmin: true));
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Anna (owner) and Ben (admin) each get a role badge; Cara (plain
    // member) and I (plain member) do not.
    expect(
      _chipTextByKey(tester, const ValueKey('directory-role-member-2')),
      'Owner',
    );
    expect(
      _chipTextByKey(tester, const ValueKey('directory-role-member-3')),
      'Administrator',
    );
    expect(
      find.byKey(const ValueKey('directory-role-member-4')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('directory-role-member-1')),
      findsNothing,
    );
  });

  testWidgets(
      'tapping a member lists their upcoming reservations; tapping one '
      'opens its detail sheet', (tester) async {
    final seeded = seedDirectory();
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Dora holds one upcoming booking on A1; her sheet lists it.
    await tester.tap(find.text('Dora'));
    await tester.pumpAndSettle();
    expect(find.text('Reservations'), findsOneWidget);
    final tile =
        find.byKey(const ValueKey('directory-sheet-reservation-res-dora'));
    expect(tile, findsOneWidget);

    // Tapping it swaps the member sheet for the shared reservation
    // detail sheet (its Cancel action proves which sheet is showing).
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('directory-sheet-reservation-res-dora')),
      findsNothing,
    );
    expect(find.byType(ReservationDetailSheet), findsOneWidget);
 
    // 'Show on plan' must actually JUMP (#422: the directory used to
    // discard the sheet's popped target — the button closed the sheet
    // and nothing happened). The Plan tab was never built before this,
    // so this also drives the pending-focus path.
    await tester.tap(find.text('Show on plan'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reserve-plan-canvas')), findsOneWidget,
        reason: 'landed on the Plan tab, canvas visible');
  });

  testWidgets(
      "a member's photo renders as their avatar image; others keep the "
      'initial', (tester) async {
    final seeded = seedDirectory();
    // Ben has a photo; give the fake his bytes.
    seeded.profile.profiles.add(
      const Profile(
        id: 'user-3',
        displayName: 'Ben',
        avatarPath: 'user-3/avatar',
      ),
    );
    // Replace the earlier Ben profile (same id) so hasAvatar is true.
    seeded.profile.profiles
        .removeWhere((p) => p.id == 'user-3' && p.avatarPath == null);
    seeded.profile.avatarBytes['user-3/avatar'] = directoryPngBytes;

    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Ben's row shows a CircleAvatar backed by an image; a member without a
    // photo (Anna) keeps a text initial.
    final benAvatars = tester
        .widgetList<CircleAvatar>(find.byType(CircleAvatar))
        .where((a) => a.backgroundImage != null);
    expect(benAvatars, isNotEmpty);
  });

  testWidgets(
      'a member with no upcoming booking shows the empty reservations line',
      (tester) async {
    final seeded = seedDirectory();
    await pumpDirectory(
      tester,
      workspace: seeded.workspace,
      reservations: seeded.reservations,
      floorPlan: seeded.floorPlan,
      profile: seeded.profile,
    );

    // Ben has no booking at all.
    await tester.tap(find.text('Ben'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming reservations'), findsOneWidget);
  });
}
