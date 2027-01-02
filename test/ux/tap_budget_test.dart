// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — the UX score, as a build output.
//
// The issue asks for the counterweight to the rest of the #1225
// programme: the backend gets more sophisticated, the interface gets
// LESS. And it names the measurement itself —
//
//   "count the taps from app open to booked, and from app open to a
//    decision made. Those two numbers are the UX score."
//
// So here they are, counted rather than estimated, and ratcheted: a
// number may go DOWN freely and may only go up with a reason in the diff.
// That is the same mechanism as `file_length_test` and `_pairBudget`,
// pointed at the thing a member actually experiences.
//
// A design pass comes before the decision surface the issue proposes
// (and this file is not it). What this does is establish what the paths
// cost TODAY, so the redesign has a number to beat instead of an
// impression to argue with.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/sessions/providers/class_directory_provider.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_guide_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../features/me/me_app.dart' show goTo, pumpMeApp;
import '../helpers/demo_classes.dart';
import '../helpers/demo_money.dart';
import '../helpers/fake_event_repository.dart';
import '../helpers/mock_providers.dart';
import '../helpers/screens/events.dart' show event, pumpEvents;
import '../helpers/screens/money_faces.dart' show openInvoice, pumpFaces;
import '../helpers/screens/onboarding_flow.dart';
import '../helpers/screens/reserve_hub.dart' show pumpHub, seatCenter;
import '../helpers/screens/studio_in_me.dart' show pumpStudioInMe, showInClasses;
import 'experience_guards.dart' show loadSheetFonts;

/// Counts the taps a path costs.
///
/// Every deliberate touch is one, whether it lands on a widget or at a
/// point on the canvas — a member does not care which. Scrolling is not
/// counted: it is a cost, but it is not a decision, and conflating the
/// two would let a redesign "win" by replacing three taps with a long
/// scroll.
class Taps {
  int count = 0;

  /// #3634 -- a tap on a row of a long list: brought into view first (a scroll, not a tap), then counted.
  Future<void> inList(WidgetTester tester, Finder finder) async {
    await showInClasses(tester, finder);
    await on(tester, finder);
  }

  Future<void> at(WidgetTester tester, Offset point) async {
    count++;
    await tester.tapAt(point);
    await tester.pumpAndSettle();
  }

  Future<void> on(WidgetTester tester, Finder finder) async {
    count++;
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }
}

void main() {
  // The two numbers. Lower them when a path gets shorter; raising one
  // needs a sentence in the pull request saying what the member got in
  // exchange.
  //
  // Both counts EXCLUDE the tap that opens the destination from the
  // shell, because the pump helpers do it — and the app boots onto the
  // hub anyway, so for booking it is not a real tap at all. Each test
  // says what it is counting.
  const bookingBudget = 2;
  const decisionBudget = 1;

  // The taps are counted in the app's own letters: those of a test are
  // twice as wide, and put a button behind the three dots of a narrow page
  // that stands in sight for a member.
  setUpAll(() => loadSheetFonts(always: true));

  testWidgets('app open to booked: the member takes the default window '
      'and taps the seat', (tester) async {
    // pumpHub boots the app and presses Reserve — the destination the
    // app already opens on.
    final repo = await pumpHub(tester);
    final taps = Taps();

    await taps.at(tester, seatCenter(tester));
    expect(find.byType(BookingSheet), findsOneWidget,
        reason: 'tapping a free seat opens the sheet');

    await taps.on(tester, find.byKey(const ValueKey('booking-confirm')));

    expect(repo.reservations, hasLength(1),
        reason: 'the booking was actually made — a tap budget over a path '
            'that does not complete measures nothing');
    expect(
      taps.count,
      lessThanOrEqualTo(bookingBudget),
      reason: 'booking a seat for the default window took ${taps.count} '
          'taps, budget $bookingBudget. This is the path the app exists '
          'for and the first number of the UX score (#1247). Lower the '
          'budget when it gets shorter; raising it needs a sentence '
          'saying what the member got in exchange.',
    );
  });

  testWidgets('app open to a decision made: the pending thing is pinned, '
      'and deciding it is one tap', (tester) async {
    // pumpEvents boots the app and opens the alerts face — where the
    // bell badge already sends somebody who has something waiting.
    final repo = await pumpEvents(
      tester,
      seed: [
        event(
          actor: 'member-2',
          status: EventStatus.pending,
        ),
      ],
    );
    final taps = Taps();

    expect(find.text('To decide'), findsOneWidget,
        reason: 'the thing needing a decision is PINNED rather than found '
            '— that is what makes the next tap the last one');

    await taps.on(tester, find.text('Accept'));

    expect(repo.events.single.status, EventStatus.confirmed,
        reason: 'the decision actually took effect');
    expect(
      taps.count,
      lessThanOrEqualTo(decisionBudget),
      reason: 'deciding a pending request took ${taps.count} taps, budget '
          '$decisionBudget. This is the second number of the UX score '
          '(#1247): what an administrator has to do to clear the thing '
          'that was waiting on them.',
    );
  });

  testWidgets('#1306 — the association case: the events bell is OFF, and a '
      'pending decision is still reachable and decided in the budget',
      (tester) async {
    // Red before #1306 S2: with eventsTab off there was no path to a
    // decision at all — the bell was gone and /events redirected away.
    final events = FakeEventRepository()
      ..events.add(event(
        actor: 'member-2',
        status: EventStatus.pending,
      ));
    await tester.pumpWidget(ProviderScope(
      overrides: [...standardTestOverrides(
        events: events,
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {
          'eventsTab': false,
          'calendarTab': true,
          'calendarHub': true,
          'calendarValidations': true,
        }),
      ), kindsOfServer],
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    const bothDecisionBudget = 2;
    final taps = Taps();

    expect(find.byKey(const ValueKey('shell-events-bell')), findsNothing,
        reason: 'the bell really is off');
    // The Calendar destination carries the count it opens on.
    expect(
      find.descendant(
          of: find.byType(Badge), matching: find.byIcon(Icons.calendar_month_outlined)),
      findsOneWidget,
      reason: 'the pending decision badges the Calendar destination',
    );

    await taps.on(tester, find.text('Calendar'));
    expect(find.byKey(const ValueKey('pending-decisions')), findsOneWidget,
        reason: 'the badge opens the content it counts');

    await taps.on(tester, find.text('Accept'));
    expect(events.events.single.status, EventStatus.confirmed,
        reason: 'the decision actually took effect');
    expect(taps.count, lessThanOrEqualTo(bothDecisionBudget),
        reason: 'with the bell off, deciding took ${taps.count} taps from '
            'launch, budget $bothDecisionBudget (#1306): one to reach the '
            'Calendar, one to decide.');
  });

  // #1247 — the three journeys that were not measured. Each counts from
  // the screen the app is on at launch, and each asserts the journey
  // actually arrived. docs/ux/JOURNEYS.md is the table.

  testWidgets('app open to an invoice explained: the member sees its lines '
      'and total', (tester) async {
    const explainBudget = 3;
    final money = DemoMoney();
    final id = await openInvoice(money, ageDays: 3);
    // pumpFaces boots the app AND taps the Money destination; that tap is
    // part of this journey, so it is counted by hand.
    await pumpFaces(tester, money: money, admin: false);
    final taps = Taps()..count = 1;

    await taps.on(tester, find.byKey(ValueKey('money-face-${MoneyFace.invoices.name}')));
    await taps.on(tester, find.byKey(ValueKey('my-invoice-$id')));

    expect(find.byKey(const ValueKey('invoice-detail-total')), findsOneWidget,
        reason: 'the explanation is on screen: what it adds up to');
    expect(find.byKey(const ValueKey('invoice-detail-line-0')), findsOneWidget,
        reason: 'and why: the first line of what was charged');
    expect(taps.count, lessThanOrEqualTo(explainBudget),
        reason: 'explaining an invoice took ${taps.count} taps, budget '
            '$explainBudget (#1247): Money, Invoices, the invoice.');
  });

  testWidgets('app open to a workspace setting changed: opening a day of the '
      'week', (tester) async {
    const settingBudget = 4; // #2288 makes personal/workspace scope an explicit choice.
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await tester.pumpWidget(ProviderScope(
      overrides: [...standardTestOverrides(workspace: workspace), kindsOfServer],
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    final taps = Taps();

    await taps.on(tester, find.byTooltip('Settings'));
    await taps.on(tester, find.byKey(const ValueKey('settings-workspace-tab')));
    final tile = find.text('Availability');
    await tester.scrollUntilVisible(tile, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await taps.on(tester, tile);
    final before = List.of(workspace.openWeekdays['ws-1'] ?? const <int>[]);
    await taps.on(tester, find.text('Sat'));

    expect(workspace.openWeekdays['ws-1'], isNot(equals(before)),
        reason: 'the setting was actually saved');
    expect(taps.count, lessThanOrEqualTo(settingBudget),
        reason: 'changing an opening day took ${taps.count} taps, budget '
            '$settingBudget (#1247, #2288): Settings, Manage workspace, Availability, the day.');
  });

  testWidgets('onboarding to a usable workspace: a name, the suggested '
      'settings, and Create', (tester) async {
    // The kind is always asked, because it decides what the business can do: the suggested settings, the kind, Next, Next
    // past the usual answers, a plan, Next, Create.
    const onboardingBudget = 7;
    final repo = await pumpWithoutWorkspace(tester);
    final taps = Taps();

    // Typing the name is input, not a decision the counter charges for.
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await tester.pump();
    for (final key in [
      'onboarding-use-suggested',
      'business-kind-coworking',
      'wizard-next',
      'wizard-next',
      'template-tiny',
      'wizard-next',
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await taps.on(tester, find.byKey(ValueKey(key)));
    }
    final create = find.text('Create workspace');
    await tester.ensureVisible(create);
    await taps.on(tester, create);

    expect(repo.workspaces, hasLength(1));
    expect(repo.createRequests.single.templateId, isNotNull,
        reason: 'usable means a room to book, not an empty space');
    // #2869 — a new space opens on its setup guide, over Reserve.
    expect(find.byType(SetupGuideScreen), findsOneWidget);
    expect(taps.count, lessThanOrEqualTo(onboardingBudget),
        reason: 'reaching a usable workspace took ${taps.count} taps, budget '
            '$onboardingBudget (#1247).');
  });

  // #3634 (studio S5) -- a place in a class, from Me. Each counts from Me's Discover (the destination, opened by the pump
  // as the other budgets' destinations are) over the Demo's reference studio, at a phone's two widths and at the desk.
  // With what the person already holds, booking is two taps: Classes, then Book; the confirmation that follows says what
  // was booked and is not a step of the booking. Cancelling is three: Classes, Cancel, and the confirmation that names the
  // business and the class before anything changes. A first purchase is not counted here: Book uses what the person holds
  // and is refused in words after the same two taps when nothing pays for the class, nothing booked; buying the pass is its
  // own act beside Book (class_directory_buy_test.dart).
  const classBookingBudget = 2;
  const classCancelBudget = 3;
  for (final size in const [Size(320, 640), Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: a class booked from Me with what the person holds, in two taps', (tester) async {
      await pumpStudioInMe(tester, size: size);
      final taps = Taps();

      await taps.on(tester, find.byKey(const ValueKey('me-discover-classes')));
      await taps.inList(tester, find.byKey(ValueKey('session-book-$demoFreeClass')));

      expect(find.byKey(const ValueKey('class-booked')), findsOneWidget, reason: 'the booking was made and said');
      expect(taps.count, lessThanOrEqualTo(classBookingBudget),
          reason: 'booking a class from Me took ${taps.count} taps at ${size.width.toInt()}, budget $classBookingBudget '
              '(#3634): Classes, Book.');
    });

    testWidgets('at ${size.width.toInt()}: a class cancelled from Me in three taps, told what is cancelled', (tester) async {
      await pumpStudioInMe(tester, size: size);
      final taps = Taps();

      await taps.on(tester, find.byKey(const ValueKey('me-discover-classes')));
      // Bruno holds a place in the Demo's second yoga class
      await taps.inList(tester, find.byKey(ValueKey('session-cancel-$demoBookedClass')));
      expect(find.byKey(const ValueKey('class-cancel-what')), findsOneWidget, reason: 'what is cancelled is said first');
      await taps.on(tester, find.byKey(const ValueKey('class-cancel-confirm')));

      await showInClasses(tester, find.byKey(ValueKey('session-book-$demoBookedClass')), up: true);
      expect(find.byKey(ValueKey('session-book-$demoBookedClass')), findsOneWidget, reason: 'the place was given back');
      expect(taps.count, lessThanOrEqualTo(classCancelBudget),
          reason: 'cancelling a class from Me took ${taps.count} taps at ${size.width.toInt()}, budget $classCancelBudget '
              '(#3634): Classes, Cancel, confirm.');
    });
  }

  testWidgets('a class that needs a pass the person does not hold is refused in words after the same two taps, booking '
      'nothing', (tester) async {
    final directory = _PaidClass();
    final router = await pumpMeApp(
      tester,
      workspace: FakeWorkspaceRepository(workspaces: []),
      size: const Size(390, 844),
      extraOverrides: [
        personalShellEnabledProvider.overrideWithValue(true),
        classDirectoryProvider.overrideWith((ref, _) => directory),
      ],
    );
    await goTo(tester, router, '/me/discover');
    final taps = Taps();

    await taps.on(tester, find.byKey(const ValueKey('me-discover-classes')));
    await taps.on(tester, find.byKey(const ValueKey('session-book-paid')));

    expect(directory.booked, isFalse);
    expect(find.byKey(const ValueKey('class-booked')), findsNothing);
    expect(find.textContaining('This session is paid for'), findsOneWidget, reason: 'the refusal says what is missing');
    expect(taps.count, classBookingBudget);
  });

  // #1339 — a test asserting `bookingBudget > 0` against a constant
  // declared eleven lines above it used to close this file. It could
  // not fail for any change to the product, and it could not fail for a
  // vacuous budget either: a budget of zero fails the real measurements
  // above, which count two taps and one. What keeps those honest is
  // that each asserts the journey ARRIVED — a reservation in the
  // repository, an event that changed status — and they are the
  // assertions that would go red if the path stopped completing.
}

/// #3634 -- one paid class whose booking the business refuses: nothing pays for it.
class _PaidClass implements ClassDirectory {
  bool booked = false;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => ClassFeed(items: [
    ClassListing(
      id: 'paid',
      workspace: 'ws-1',
      service: 'Reformer',
      name: 'Studio Lumière',
      start: DateTime.utc(2026, 12, 14, 9),
      end: DateTime.utc(2026, 12, 14, 10),
      capacity: 6,
      left: 2,
      price: 2500,
      currency: 'EUR',
    ),
  ]);

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {}

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async =>
      throw const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "payment_needed"}');

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) => throw UnimplementedError('this journey books, it does not buy');

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product, {required String requestId, PersonalInfo? buyer, bool monthly = false}) =>
      throw UnimplementedError('this journey books, it does not buy');

  @override
  Future<ClassPurchase> release(String workspace, String purchase) => throw UnimplementedError('this journey books, it does not buy');
}
