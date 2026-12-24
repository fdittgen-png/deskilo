// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a running guide costs the app it lies over: how often its layer is
// built and how often the whole element tree is searched for the control the
// step points at. The layer is the real one, with the real recorder around it,
// and time passes as on a device: a frame is drawn only when one was asked for.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/presentation/guide_host/guide_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/guide_player_app.dart';

/// Counts the searches: a search for a control asks every widget for its key,
/// and nothing else asks this one while its page is not built again.
class _Probe extends StatelessWidget {
  const _Probe(this.onAsked);

  /// Called each time the key is asked for.
  final VoidCallback onAsked;

  @override
  Key? get key {
    onAsked();
    return null;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// What the guide did since the last [reset].
class _Cost {
  int searches = 0;
  int builds = 0;
  int frames = 0;

  /// Begins to count anew.
  void reset() => searches = builds = frames = 0;
}

/// Lets [time] pass as a device does: a frame only where one was asked for.
Future<void> _live(WidgetTester tester, Duration time, _Cost cost) async {
  const step = Duration(milliseconds: 50);
  for (var passed = Duration.zero; passed < time; passed += step) {
    await tester.binding.delayed(step);
    if (!tester.binding.hasScheduledFrame) continue;
    cost.frames++;
    await tester.pump();
  }
}

/// Runs [body] while a guide points at the button of [form], after its ring
/// came to rest, and counts what the guide does.
Future<void> _measured(
  WidgetTester tester,
  Widget form,
  Future<void> Function(_Cost cost, ProviderContainer container) body,
) async {
  final cost = _Cost();
  final container = await pumpPlayer(
    tester,
    form: Stack(children: [form, _Probe(() => cost.searches++)]),
  );
  final before = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, _) {
    if (e.widget is GuideHostLayer) cost.builds++;
  };
  try {
    container
        .read(guideSessionProvider.notifier)
        .start(guideOf([performStep('g1', RecorderActions.uiTap, buttonKey)]));
    await tester.pump();
    await _live(tester, const Duration(seconds: 12), cost);
    cost.reset();
    await body(cost, container);
  } finally {
    debugOnRebuildDirtyWidget = before;
  }
  await endPlayer(tester, container);
}

void main() {
  testWidgets('ten taps beside the guide do not build it', (tester) async {
    await _measured(tester, const PlayerForm(), (cost, container) async {
      // The place is looked up once: a finder asks for the keys as well.
      final beside = tester.getCenter(find.byKey(const ValueKey(switchKey)));
      cost.reset();
      for (var i = 0; i < 10; i++) {
        await tester.tapAt(beside);
        await _live(tester, const Duration(seconds: 2), cost);
      }
      expect(stepStatus(container, 'g1'), 'pending');
      // One look after each tap: it might have changed the page.
      expect(
        (builds: cost.builds, searches: cost.searches),
        (builds: 0, searches: 10),
      );
    });
  });

  for (final (where, form) in const [
    ('on the page', PlayerForm()),
    ('missing', Scaffold()),
  ]) {
    testWidgets('ten quiet seconds cost nothing, the control $where', (
      tester,
    ) async {
      await _measured(tester, form, (cost, _) async {
        await _live(tester, const Duration(seconds: 10), cost);
        expect(
          (builds: cost.builds, searches: cost.searches, frames: cost.frames),
          (builds: 0, searches: 0, frames: 0),
        );
      });
    });
  }
}
