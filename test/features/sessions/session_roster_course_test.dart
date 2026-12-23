// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course on the roster of one of its evenings: what is owed is named with the course and its one amount, an invoice
// settles it and no pass is offered, settled from one evening it is paid on all of them, and a course given up that is
// still owed stands below the people until it is settled. Whoever may not read the money sees no amount.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_session_courses.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_studio_course.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/providers/place_settlement_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _wide = Size(1440, 900);

/// The session of evening [n] of the course, from the first.
String _evening(int n) => '$demoStudioCourseSeriesId-$n';

/// Settles in memory for Studio Brighton, whichever business the app names, after answering [failures] first; [asked]
/// are the ways it was asked for.
class _Settlement implements PlaceSettlementPort {
  _Settlement(this._inner, this.failures);

  final PlaceSettlementPort _inner;
  final List<Object> failures;
  final List<SettleHow> asked = [];

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) {
    asked.add(how);
    if (failures.isNotEmpty) return Future.error(failures.removeAt(0));
    return _inner.settle(
      demoStudioSpaceId,
      requestId: requestId,
      bookingId: bookingId,
      how: how,
    );
  }
}

/// Studio Brighton's course a week before it starts: Ellie paid it by invoice, Priya owes it. [money] is whether the
/// reader is told what is owed.
class _Studio {
  _Studio({bool money = true, List<Object> failures = const []}) {
    _money
      ..services.add(demoBrightonCourse)
      ..standaloneInvoiceCommands.currency = 'GBP'
      ..standaloneInvoiceCommands.business =
          (DemoFixture.build()..revealStudio())
              .space(DemoSpaceKey.studio)
              .workspaces;
    seedStudioCourseInvoice(_money, now);
    courses = demoBookOf(_money, () => now).courses!
      ..me = () => demoStudioCourseOpen.memberId;
    roster = InMemorySessionRoster(
      sessions: const [],
      mine: const {},
      now: () => now,
      tellsMoney: () => money,
    )..courses = courses;
    settlement = _Settlement(InMemoryPlaceSettlement(roster), [...failures]);
  }

  DateTime now = DateTime.utc(2026, 12, 14, 8);
  late final DemoMoney _money = DemoMoney(clock: () => now)..invoices.clear();
  late final DemoSessionCourses courses;
  late final InMemorySessionRoster roster;
  late final _Settlement settlement;

  /// Priya gives her course up on the morning of its first evening, after the deadline: she owes it all the same.
  Future<void> givenUpLate() async {
    final course = (await courses.courses(demoStudioSpaceId)).single;
    now = DateTime.utc(2026, 12, 21, 8);
    await courses.cancel(
      demoStudioSpaceId,
      requestId: 'late',
      enrolmentId: course.enrolment!.id,
    );
  }

  /// The booking of [memberId] on evening [n].
  String bookingOf(String memberId, int n) => roster
      .sessionOf(_evening(n))!
      .places
      .singleWhere((p) => p.memberId == memberId)
      .bookingId;

  /// Priya's booking on evening [n].
  String priya(int n) => bookingOf(demoStudioCourseOpen.memberId, n);
}

/// The app on the roster of evening [n] of [studio]'s course.
Future<void> _pump(
  WidgetTester tester,
  _Studio studio, {
  Size size = _phone,
  int n = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: studio.roster),
        placeSettlementPortProvider.overrideWithValue(studio.settlement),
        // every feature but the filming, which shows invented people
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await _open(tester, n);
}

/// Opens the roster of evening [n] above what is shown.
Future<void> _open(WidgetTester tester, int n) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).last))
        .push(Routes.sessionRosterOf(_evening(n))),
  );
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// What the row of [booking] says of its payment.
String? _payment(WidgetTester tester, String booking) =>
    tester.any(_key('roster-payment-$booking'))
    ? tester.widget<Text>(_key('roster-payment-$booking')).data
    : null;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Charges the course of [booking]: from the row's menu on a phone, by its button on a wider window.
Future<void> _charge(WidgetTester tester, String booking, Size size) async {
  if (size == _phone) await _tap(tester, _key('roster-pay-more-$booking'));
  await _tap(tester, _key('roster-pay-$booking-invoice'));
}

void main() {
  const open =
      'Course: $demoStudioCourseTitle · £90.00 open for the whole course';
  const charged = 'Course: $demoStudioCourseTitle · Charged · invoice ';

  for (final size in const [_phone, Size(768, 1024), _wide]) {
    final width = size.width.toInt();

    testWidgets(
      'at $width: the course is named with its one amount, and settled from one evening it is paid on the next',
      (tester) async {
        final studio = _Studio();
        await _pump(tester, studio, size: size, n: 2);
        expect(_payment(tester, studio.priya(2)), open);
        expect(
          _payment(tester, studio.bookingOf(demoStudioCoursePaid.memberId, 2)),
          startsWith(charged),
        );
        expect(
          tester.widget<Text>(_key('roster-open-total')).data,
          '1 open · £90.00',
        );
        if (size == _phone) {
          await _tap(tester, _key('roster-pay-more-${studio.priya(2)}'));
        }
        expect(find.text('Charge this course'), findsOneWidget);
        for (final way in ['pass', 'sell']) {
          expect(
            _key('roster-pay-${studio.priya(2)}-$way'),
            findsNothing,
            reason: 'no pass pays a course',
          );
        }
        await _tap(tester, _key('roster-pay-${studio.priya(2)}-invoice'));
        expect(studio.settlement.asked, [SettleHow.invoice]);
        final paid = _payment(tester, studio.priya(2));
        expect(paid, startsWith(charged));
        expect(_key('roster-open-total'), findsNothing);

        await _open(tester, 3);
        expect(
          _payment(tester, studio.priya(3)),
          paid,
          reason: 'one invoice, on each evening',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'at $width: a course given up and still owed stands below the people until it is settled',
      (tester) async {
        final studio = _Studio();
        final booking = studio.priya(1);
        await studio.givenUpLate();
        await _pump(tester, studio, size: size);
        expect(find.text('Cancelled courses, still open'), findsOneWidget);
        final card = _key('roster-course-owed-$booking');
        expect(
          find.descendant(
            of: card,
            matching: find.text(demoStudioCourseOpen.name),
          ),
          findsOneWidget,
        );
        expect(_payment(tester, booking), open);
        expect(
          tester.widget<Text>(_key('roster-open-total')).data,
          '1 open · £90.00',
        );
        await _charge(tester, booking, size);
        expect(card, findsNothing);
        expect(find.text('Cancelled courses, still open'), findsNothing);
        expect(
          find.textContaining('${demoStudioCourseOpen.name}: invoice'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a course refused because no pass pays it says so', (
    tester,
  ) async {
    final studio = _Studio(
      failures: [
        const PostgrestException(
          message: 'refused',
          code: DkCode.dko14,
          details:
              '{"reason": "course_no_pass", "course": "$demoStudioCourseTitle"}',
        ),
      ],
    );
    await _pump(tester, studio);
    await _charge(tester, studio.priya(1), _phone);
    expect(
      find.text('A course is settled by an invoice, not by a pass.'),
      findsOneWidget,
    );
    expect(_payment(tester, studio.priya(1)), open);
  });

  testWidgets('a lost answer speaks of the course and never says paid', (
    tester,
  ) async {
    final studio = _Studio(failures: [TimeoutException('dropped')]);
    await _pump(tester, studio, size: _wide);
    await _charge(tester, studio.priya(1), _wide);
    expect(
      find.textContaining('it is not known whether this course is paid'),
      findsOneWidget,
    );
    expect(_payment(tester, studio.priya(1)), open);
  });

  testWidgets(
    'an invoice of a course that cannot be written says what is missing',
    (tester) async {
      final studio = _Studio(
        failures: [
          const PostgrestException(
            message: 'invoice_essentials_missing',
            code: DkCode.dki01,
            details: 'buyer_address',
          ),
        ],
      );
      await _pump(tester, studio, size: _wide);
      await _charge(tester, studio.priya(1), _wide);
      expect(
        find.textContaining('This course cannot be invoiced yet. Missing: '),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a reader without the money right sees the people, no amount and no course given up',
    (tester) async {
      final studio = _Studio(money: false);
      await _pump(tester, studio, n: 2);
      expect(_key('roster-place-${studio.priya(2)}'), findsOneWidget);
      expect(find.textContaining('£'), findsNothing);
      expect(find.textContaining('Course:'), findsNothing);
      await studio.givenUpLate();
      await _open(tester, 1);
      expect(find.text('Cancelled courses, still open'), findsNothing);
      expect(find.textContaining('£'), findsNothing);
    },
  );
}
