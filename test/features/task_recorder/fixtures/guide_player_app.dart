// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A small app with the real recorder layer and the real guide pane around one
// form, so that a test sees what the player notices of a person's work.
import 'dart:ui' as ui;

import 'package:deskilo/core/observe/task_observer.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_replay.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/presentation/recorder_gate.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/memory_recorder_log_backend.dart';
import 'recording_fixtures.dart';

/// The names the generated vocabulary knows, given to the controls of the form.
const fieldKey = 'me-workspaces';
const switchKey = 'me-help';
const buttonKey = 'drawer-members';

/// The command that the form's button starts.
final String formCommand = uiCommandMessages.first;

/// A step that waits for [action] on [target].
GuideStep performStep(
  String id,
  String action,
  String? target, {
  bool optional = false,
  String destination = '/members',
}) => GuideStep(
  id: id,
  kind: GuideStepKind.perform,
  action: action,
  target: target,
  destination: destination,
  optional: optional,
);

/// A step that waits for the answer of [formCommand], with one advice.
GuideStep commandStep(String id, {String destination = '/members'}) =>
    GuideStep(
      id: id,
      kind: GuideStepKind.perform,
      action: RecorderActions.uiCommand,
      target: formCommand,
      destination: destination,
      expectedOutcomes: const {RecorderOutcomes.commandDone},
      recovery: [
        GuideStep(
          id: '${id}r1',
          kind: GuideStepKind.instruction,
          text: 'Correct it.',
          destination: destination,
        ),
      ],
    );

/// A runnable guide of [steps].
TaskGuide guideOf(List<GuideStep> steps) => TaskGuide(
  actionContractVersion: actionContractVersion,
  title: 'Test',
  steps: steps,
);

/// The facts about the person, which a test may change under a running guide.
class FactsNotifier extends Notifier<GuideReplayFacts?> {
  @override
  GuideReplayFacts? build() => null;

  /// Puts the person into the business [id], called [name].
  void business(String id, String name, {bool member = true}) =>
      state = GuideReplayFacts(
        accountDigest: canaryScope.digest,
        workspaceId: id,
        workspaceName: name,
        featureOn: true,
        activeMember: member,
      );
}

/// Holds the facts of the test.
final factsProvider = NotifierProvider<FactsNotifier, GuideReplayFacts?>(
  FactsNotifier.new,
);

/// The form: a field, a switch, and a button that runs [formCommand].
class PlayerForm extends ConsumerStatefulWidget {
  const PlayerForm({this.switchWorks = true, super.key});

  /// Whether the switch follows the person, or refuses to change.
  final bool switchWorks;

  @override
  ConsumerState<PlayerForm> createState() => _PlayerFormState();
}

class _PlayerFormState extends ConsumerState<PlayerForm> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const TextField(key: ValueKey(fieldKey)),
        Switch(
          key: const ValueKey(switchKey),
          value: _on,
          onChanged: (on) {
            if (widget.switchWorks) setState(() => _on = on);
          },
        ),
        FilledButton(
          key: const ValueKey(buttonKey),
          onPressed: () => taskObserver.attempt(RecorderActions.uiCommand,
            target: formCommand,
          )?.resolve(RecorderOutcomes.commandDone),
          child: const Text('go'),
        ),
      ],
    ),
  );
}

/// Shows [form] in the app, [width] logical pixels wide. [overrides] change what
/// else the app is given.
Future<ProviderContainer> pumpPlayer(
  WidgetTester tester, {
  Widget form = const PlayerForm(),
  double width = 900,
  List<String> pages = const ['/members', '/me'],
  String start = '/members',
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      recorderScopeProvider.overrideWithValue(canaryScope),
      taskRecorderAvailableProvider.overrideWithValue(true),
      guideReplayFactsProvider.overrideWith((ref) => ref.watch(factsProvider)),
      recorderStoreProvider.overrideWithValue(
        RecorderStore(
          backend: MemoryRecorderLogBackend(),
          namespace: canaryNamespace,
        ),
      ),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: start,
    routes: [
      for (final page in pages) GoRoute(path: page, builder: (_, _) => form),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
        builder: (_, child) =>
            RecorderFrame(router: router, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Lets the frames and the pane's own timers of one action pass.
Future<void> settleGuide(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
}

/// What the running guide says about the step [id].
String stepStatus(ProviderContainer c, String id) =>
    c.read(guideSessionProvider).run!.statusOf(id).name;

/// Closes the guide and the app, so that no timer outlives the test.
Future<void> endPlayer(WidgetTester tester, ProviderContainer c) async {
  c.read(guideSessionProvider.notifier).close();
  await tester.pumpWidget(const SizedBox());
}

/// The ways a person has to use a control.
enum PressWay { pointer, keyboard, screenReader }

/// Uses the control with the string key [key] in one of the [PressWay]s.
Future<void> press(WidgetTester tester, String key, PressWay way) async {
  final control = find.byKey(ValueKey(key));
  switch (way) {
    case PressWay.pointer:
      await tester.tap(control);
    case PressWay.keyboard:
      final element = tester.element(control);
      bool inside(FocusNode node) {
        var found = false;
        node.context?.visitAncestorElements((e) {
          found = identical(e, element);
          return !found;
        });
        return found;
      }
      FocusManager.instance.rootScope.descendants
          .firstWhere((n) => n.canRequestFocus && inside(n))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    case PressWay.screenReader:
      // Through the platform's own door, as a real screen reader comes in.
      tester.binding.platformDispatcher.onSemanticsActionEvent!(
        ui.SemanticsActionEvent(
          type: SemanticsAction.tap,
          viewId: tester.view.viewId,
          nodeId: tester.getSemantics(control).id,
        ),
      );
  }
  await settleGuide(tester);
}
