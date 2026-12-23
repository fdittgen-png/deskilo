// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2593 C2 - a guide is not a permission, and no judge either. Whether the
// person may do its commands is asked when it starts and when it goes on after
// a pause; in between the app's own command answers for itself, and what it
// confirmed counts. An answer that comes back after the workspace changed is
// never attributed to the new workspace.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_replay.dart';
import 'package:deskilo/features/task_recorder/guide/guide_runner.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart'
    show ReplayRefusal, ReplayRequest, ReplayVerdict;
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/recording_fixtures.dart';

class _Facts extends Notifier<GuideReplayFacts?> {
  @override
  GuideReplayFacts? build() => _facts();
  void set(GuideReplayFacts? next) => state = next;
}

final _factsProvider = NotifierProvider<_Facts, GuideReplayFacts?>(_Facts.new);

GuideReplayFacts _facts({
  String workspace = 'ws-a',
  bool member = true,
  bool staff = false,
  bool feature = true,
}) => GuideReplayFacts(
  accountDigest: canaryScope.digest,
  workspaceId: workspace,
  featureOn: feature,
  activeMember: member,
  actsForReservations: staff,
);

TaskGuide _bookingGuide() => TaskGuide(
  actionContractVersion: actionContractVersion,
  steps: [
    const GuideStep(
      id: 'g1',
      kind: GuideStepKind.perform,
      action: RecorderActions.confirmBooking,
      destination: '/reserve',
      expectedOutcomes: {RecorderOutcomes.bookingConfirmed},
    ),
  ],
);

void main() {
  test('a booking recorded for another member needs the staff right today', () {
    GuideReplayFacts? facts = _facts();
    final authorizer = DeskiloReplayAuthorizer(() => facts);
    const other = ReplayRequest(
      action: RecorderActions.confirmBooking,
      payload: {'for_whom': 'other_member'},
    );
    final scope = authorizer.currentScope()!;
    expect(
      authorizer.authorizeNow(other, scope).verdict,
      ReplayVerdict.refused,
    );
    facts = _facts(staff: true);
    expect(
      authorizer.authorizeNow(other, scope).verdict,
      ReplayVerdict.allowed,
    );
    facts = _facts(workspace: 'ws-b', staff: true);
    expect(
      authorizer.authorizeNow(other, scope).reason,
      ReplayRefusal.scopeChanged,
    );
  });

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        recorderScopeProvider.overrideWithValue(canaryScope),
        taskRecorderAvailableProvider.overrideWith((ref) => true),
        guideReplayFactsProvider.overrideWith(
          (ref) => ref.watch(_factsProvider),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  GuideSession start(ProviderContainer c) {
    final session = c.read(guideSessionProvider.notifier);
    expect(session.start(_bookingGuide()), isTrue);
    return session;
  }

  test('the same person in the same workspace is allowed', () {
    final c = make();
    final session = start(c);
    final token = session.action(RecorderActions.confirmBooking);
    expect(token, isNotNull);
    session.outcome(RecorderOutcomes.bookingConfirmed, token: token);
    expect(c.read(guideSessionProvider).run!.state, GuideRunState.completed);
  });

  for (final entry in <String, GuideReplayFacts>{
    'membership lost': _facts(member: false),
    'feature turned off': _facts(feature: false),
  }.entries) {
    test('${entry.key}: no start and no going on, but a confirmed answer '
        'counts', () {
      final c = make();
      final facts = c.read(_factsProvider.notifier)..set(entry.value);
      final session = c.read(guideSessionProvider.notifier);
      expect(session.start(_bookingGuide()), isFalse);
      facts.set(_facts());
      start(c);
      c.read(guideSessionProvider).run!.pause();
      facts.set(entry.value);
      expect(session.resume(), isFalse);
      facts.set(_facts());
      expect(session.resume(), isTrue);
      facts.set(entry.value);
      final token = session.action(RecorderActions.confirmBooking);
      session.outcome(RecorderOutcomes.bookingConfirmed, token: token);
      expect(c.read(guideSessionProvider).run!.state, GuideRunState.completed);
    });
  }

  test('an answer that comes after signing out completes nothing', () {
    final c = make();
    final session = start(c);
    final token = session.action(RecorderActions.confirmBooking);
    c.read(_factsProvider.notifier).set(null);
    session.outcome(RecorderOutcomes.bookingConfirmed, token: token);
    expect(
      c.read(guideSessionProvider).run!.statusOf('g1'),
      GuideStepStatus.pending,
    );
  });

  test('an answer that comes back in another workspace completes nothing', () {
    final c = make();
    final session = start(c);
    final token = session.action(RecorderActions.confirmBooking);
    expect(token, isNotNull);
    c.read(_factsProvider.notifier).set(_facts(workspace: 'ws-b'));
    session.outcome(RecorderOutcomes.bookingConfirmed, token: token);
    final run = c.read(guideSessionProvider).run!;
    expect(run.statusOf('g1'), GuideStepStatus.pending);
    expect(run.uncertain, isTrue);
    // The guide belongs to the first workspace: it waits, and goes on there.
    expect(run.state, GuideRunState.paused);
    expect(session.action(RecorderActions.confirmBooking), isNull);
    expect(session.resume(), isFalse);
    c.read(_factsProvider.notifier).set(_facts());
    expect(session.resume(), isTrue);
    final again = session.action(RecorderActions.confirmBooking);
    expect(again, isNotNull);
    session.outcome(RecorderOutcomes.bookingConfirmed, token: again);
    expect(c.read(guideSessionProvider).run!.state, GuideRunState.completed);
  });
}
