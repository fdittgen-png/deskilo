// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guide works only when something changed, and still misses nothing: its
// ring stays on a control that scrolls, a control that comes late is found,
// one that goes away is said to be missing, and a second one of the same name
// ends the pointing. Time passes as on a device, so what is seen here is seen
// without anybody touching the screen.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/device_time.dart';
import 'fixtures/guide_player_app.dart';

/// Finds what carries the string key [key].
Finder _key(String key) => find.byKey(ValueKey(key));

/// The control the guide points at.
Widget _control([String text = 'go']) => FilledButton(
  key: const ValueKey(buttonKey),
  onPressed: () {},
  child: Text(text),
);

/// Starts a guide that points at [_control] on [form], and lets it look.
Future<ProviderContainer> _pointing(WidgetTester tester, Widget form) async {
  final container = await pumpPlayer(tester, form: form);
  _start(container);
  await tester.pump();
  await liveFor(tester, const Duration(seconds: 1));
  return container;
}

/// Starts a guide of one step.
void _start(ProviderContainer container) => container
    .read(guideSessionProvider.notifier)
    .start(guideOf([performStep('g1', RecorderActions.uiTap, buttonKey)]));

/// A page that shows as many controls as [count] says.
Widget _counted(ValueNotifier<int> count) => Scaffold(
  body: ValueListenableBuilder(
    valueListenable: count,
    builder: (_, shown, _) => Column(
      children: [
        for (var i = 0; i < shown; i++) SizedBox(child: _control('go $i')),
      ],
    ),
  ),
);

/// Checks that the ring lies around the control, in the middle of it.
void _expectRingOnControl(WidgetTester tester) => expect(
  (tester.getCenter(_key('guide-host-ring')) - tester.getCenter(_key(buttonKey)))
      .distance,
  lessThan(0.5),
);

void main() {
  testWidgets('the ring stays on a control that scrolls, frame by frame, and '
      'the pane is not built for it', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final container = await _pointing(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              const SizedBox(height: 900),
              _control(),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    _expectRingOnControl(tester);
    var panes = 0;
    await watchingBuilds((built) {
      if (built is GuidePane) panes++;
    }, () async {
      for (var y = 20.0; y <= 800; y += 60) {
        scroll.jumpTo(y);
        // One frame moves the page, the next one the ring.
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        _expectRingOnControl(tester);
      }
    });
    expect(panes, 0);
    await endPlayer(tester, container);
  });

  testWidgets('a control that comes late is found, one that goes away is '
      'missing, a second one ends the pointing', (tester) async {
    final count = ValueNotifier(0);
    addTearDown(count.dispose);
    final container = await _pointing(tester, _counted(count));
    expect(_key('guide-host-not-on-screen'), findsOneWidget);
    expect(_key('guide-host-ring'), findsNothing);

    // Long after the guide came to rest: no clock is left that would look.
    await liveFor(tester, const Duration(seconds: 12));
    count.value = 1;
    await liveFor(tester, const Duration(seconds: 1));
    expect(_key('guide-host-not-on-screen'), findsNothing);
    _expectRingOnControl(tester);

    await liveFor(tester, const Duration(seconds: 12));
    count.value = 2;
    await liveFor(tester, const Duration(seconds: 1));
    expect(_key('guide-host-twice'), findsOneWidget);
    expect(_key('guide-host-ring'), findsNothing);

    await liveFor(tester, const Duration(seconds: 12));
    count.value = 1;
    await liveFor(tester, const Duration(seconds: 1));
    expect(_key('guide-host-twice'), findsNothing);
    _expectRingOnControl(tester);

    await liveFor(tester, const Duration(seconds: 12));
    count.value = 0;
    await liveFor(tester, const Duration(seconds: 1));
    expect(_key('guide-host-not-on-screen'), findsOneWidget);
    expect(_key('guide-host-ring'), findsNothing);
    await endPlayer(tester, container);
  });

  testWidgets('a guide that was folded away and closed leaves nothing to the '
      'next one', (tester) async {
    final container = await _pointing(tester, Scaffold(body: _control()));
    await tester.tap(_key('guide-host-minimize'));
    await liveFor(tester, const Duration(seconds: 1));
    expect(find.byType(GuideBubble), findsOneWidget);
    container.read(guideSessionProvider.notifier).close();
    await liveFor(tester, const Duration(seconds: 1));
    expect(_key('guide-host-ring'), findsNothing);
    _start(container);
    await liveFor(tester, const Duration(seconds: 1));
    expect(find.byType(GuideBubble), findsNothing);
    expect(find.byType(GuidePane), findsOneWidget);
    _expectRingOnControl(tester);
    await endPlayer(tester, container);
  });

  testWidgets('what is no part of the guide makes no new state, what is part '
      'of it does', (tester) async {
    final container = await _pointing(tester, Scaffold(body: _control()));
    final session = container.read(guideSessionProvider.notifier);
    final before = container.read(guideSessionProvider);
    session
      ..action(RecorderActions.uiTap, target: switchKey)
      ..back()
      ..outcome(RecorderOutcomes.commandDone, token: null);
    expect(container.read(guideSessionProvider), same(before));
    session.action(RecorderActions.uiTap, target: buttonKey);
    final after = container.read(guideSessionProvider);
    expect(after, isNot(same(before)));
    expect(after.run!.state.name, 'completed');
    session.close();
    final closed = container.read(guideSessionProvider);
    expect(closed.run, isNull);
    session.close();
    expect(container.read(guideSessionProvider), same(closed));
    await endPlayer(tester, container);
  });
}
