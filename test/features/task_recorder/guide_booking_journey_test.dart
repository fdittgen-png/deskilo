// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — the whole loop on the real app: a booking is recorded, the
// recording becomes a draft guide, the guide starts in the current scope
// and another person follows it on the REAL Reserve hub and booking sheet.
// Choosing the place completes its step; tapping Confirm only makes the
// confirm step wait; the booking command's real answer completes it.
// The guide books nothing itself: exactly one more create call, the one
// the person made. A refused booking keeps the step open and shows the
// recovery, with truthful progress.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_center_button.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/app_guides.dart'
    hide GuideRun;
import 'package:deskilo/features/task_recorder/guide/builtin_guides.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_alive.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo_task_recording/guide_run.dart' show GuideRun;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/memory_recorder_log_backend.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/reserve_hub.dart' show seatCenter;
import 'fixtures/guide_player_app.dart' show settleGuide;
import 'fixtures/recording_fixtures.dart';

class _RefusingRepository extends FakeReservationRepository {
  @override
  Future<String> create({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
    bool checkIn = false,
    String? requestId,
  }) async {
    createCalls++;
    throw const PostgrestException(message: 'overlap');
  }
}

/// Refuses the first booking and accepts every later one.
class _RefusingOnceRepository extends FakeReservationRepository {
  bool _refused = false;

  @override
  Future<String> create({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
    bool checkIn = false,
    String? requestId,
  }) async {
    if (!_refused) {
      _refused = true;
      throw const PostgrestException(message: 'overlap');
    }
    return super.create(
      workspaceId: workspaceId,
      seatId: seatId,
      deskId: deskId,
      officeId: officeId,
      levelId: levelId,
      startsAt: startsAt,
      endsAt: endsAt,
      checkIn: checkIn,
      requestId: requestId,
    );
  }
}

/// Starts "Book a place" and marks its introduction as read.
Future<void> _startBuiltin(WidgetTester tester, ProviderContainer c) async {
  c
      .read(guideSessionProvider.notifier)
      .start(builtinGuide(englishL10n, BuiltinGuide.bookAPlace));
  await settleGuide(tester);
  await tester.tap(find.byKey(const ValueKey('guide-host-done')));
  await settleGuide(tester);
}

Future<({ProviderContainer container, FakeReservationRepository repo})> _pump(
  WidgetTester tester, {
  FakeReservationRepository? repo,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final reservations = repo ?? FakeReservationRepository();
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        reservations: reservations,
        workspace: FakeWorkspaceRepository.withWorkspace()
          ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
          ..openWeekdays['ws-1'] = const [1, 2, 3, 4, 5, 6, 7],
      ),
      recorderStoreProvider.overrideWithValue(
        RecorderStore(
          backend: MemoryRecorderLogBackend(),
          namespace: canaryNamespace,
        ),
      ),
      recorderScopeProvider.overrideWithValue(canaryScope),
      taskRecorderAvailableProvider.overrideWith((ref) => true),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const DeskiloApp()),
  );
  await tester.pumpAndSettle();
  return (container: container, repo: reservations);
}

Future<void> _openReserve(WidgetTester tester) async {
  await tester.tap(find.byType(ShellCenterButton));
  await tester.pumpAndSettle();
}

Future<void> _chooseA1(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pumpAndSettle();
  expect(find.byType(BookingSheet), findsOneWidget);
}

GuideRun _run(ProviderContainer c) => c.read(guideSessionProvider).run!;

Future<void> _done(WidgetTester tester, ProviderContainer c) async {
  c.read(guideSessionProvider.notifier).close();
  await tester.pumpWidget(const SizedBox());
  c.dispose();
}

void main() {
  testWidgets('record → draft → start → follow on the real Reserve UI → the '
      'real answer completes the guide', (tester) async {
    // 1. Someone records booking a place.
    final author = await _pump(tester);
    author.container.read(recorderOpenedProvider.notifier).open();
    final recorder = author.container.read(recorderControllerProvider);
    expect(await recorder.start(scope: canaryScope), isTrue);
    await _openReserve(tester);
    await _chooseA1(tester);
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await tester.pumpAndSettle();
    final recording = (await recorder.stop())!;
    expect(author.repo.createCalls, 1);
    await tester.pumpWidget(const SizedBox());
    author.container.dispose();

    // 2. The recording becomes a reviewed draft (codec round trip).
    final decoded = decodeGuideText(encodeGuideText(compileGuide(recording)));
    expect(decoded.runnable, isTrue);
    final guide = decoded.guide!;
    expect(
      guide.steps.map((s) => s.action),
      containsAllInOrder([
        RecorderActions.selectResource,
        RecorderActions.confirmBooking,
      ]),
    );

    // 3. Another session follows it, nothing recorded.
    final hub = await _pump(tester);
    final c = hub.container;
    expect(c.read(guideSessionProvider.notifier).start(guide), isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide-host')), findsOneWidget);
    await _openReserve(tester);
    // Steps already true here (a view, a day) are skipped — skipped, not done.
    while (_run(c).current!.action != RecorderActions.selectResource) {
      await tester.tap(find.byKey(const ValueKey('guide-host-skip')));
      await tester.pumpAndSettle();
    }

    // 4. Choosing the place on the real plan completes its step.
    await _chooseA1(tester);
    expect(_run(c).current!.action, RecorderActions.confirmBooking);
    final confirmStep = _run(c).current!.id;
    expect(_run(c).statusOf(confirmStep), GuideStepStatus.pending);

    // 5. Confirm: the real answer completes it.
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await tester.pumpAndSettle();
    expect(_run(c).statusOf(confirmStep), GuideStepStatus.done);
    expect(_run(c).state, GuideRunState.completed);
    expect(find.byKey(const ValueKey('guide-host-completed')), findsOneWidget);
    // The guide booked nothing itself: one create, the person's own.
    expect(hub.repo.createCalls, 1);
    expect(hub.repo.reservations, hasLength(1));
    await _done(tester, c);
  });

  testWidgets('the included guide reaches its end for a person who accepts '
      "today's date and books, without Skip", (tester) async {
    final hub = await _pump(tester);
    final c = hub.container;
    await _startBuiltin(tester, c);
    await _openReserve(tester);
    await _chooseA1(tester);
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await settleGuide(tester);
    expect(_run(c).state, GuideRunState.completed);
    expect(find.text(englishL10n.guideHostCompleted), findsOneWidget);
    expect(hub.repo.reservations, hasLength(1));
    await _done(tester, c);
  });

  testWidgets('a refused booking, corrected and repeated, is one booking and '
      'the end of the guide', (tester) async {
    final hub = await _pump(tester, repo: _RefusingOnceRepository());
    final c = hub.container;
    await _startBuiltin(tester, c);
    await _openReserve(tester);
    await _chooseA1(tester);
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await settleGuide(tester);
    expect(find.byKey(const ValueKey('guide-host-recovery')), findsOneWidget);
    // The person repeats it straight away, the advice still showing.
    // The app's message and the guide's card lie over the button: the message
    // goes by itself, and folded away the guide goes on listening.
    await tester.pump(const Duration(seconds: 12));
    await settleGuide(tester);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.byKey(const ValueKey('guide-host-minimize')));
    await settleGuide(tester);
    await _chooseA1(tester);
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await settleGuide(tester);
    expect(_run(c).state, GuideRunState.completed);
    expect(hub.repo.reservations, hasLength(1));
    await _done(tester, c);
  });

  testWidgets('a refused booking keeps the step open and shows the recovery', (
    tester,
  ) async {
    final hub = await _pump(tester, repo: _RefusingRepository());
    final c = hub.container;
    expect(
      c
          .read(guideSessionProvider.notifier)
          .start(builtinGuide(englishL10n, BuiltinGuide.bookAPlace)),
      isTrue,
    );
    await tester.pumpAndSettle();
    // The introduction is acknowledged, never "verified".
    await tester.tap(find.byKey(const ValueKey('guide-host-done')));
    await tester.pumpAndSettle();
    expect(_run(c).statusOf('g1'), GuideStepStatus.acknowledged);
    await _openReserve(tester);
    while (_run(c).current!.action != RecorderActions.selectResource) {
      await tester.tap(find.byKey(const ValueKey('guide-host-skip')));
      await tester.pumpAndSettle();
    }
    await _chooseA1(tester);
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await tester.pumpAndSettle();

    expect(hub.repo.createCalls, 1);
    expect(_run(c).statusOf('g6'), GuideStepStatus.pending);
    expect(_run(c).current!.id, 'g6r1');
    expect(find.byKey(const ValueKey('guide-host-recovery')), findsOneWidget);
    expect(_run(c).state, GuideRunState.running);
    await _done(tester, c);
  });
}
