// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time as a device lives it. A pump() draws a frame whether or not the app
// asked for one, which hides both work done for nothing and a change that
// nobody would ever get to see.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lets [time] pass and draws a frame only where the app asked for one; the
/// answer is how many it asked for.
Future<int> liveFor(WidgetTester tester, Duration time) async {
  const step = Duration(milliseconds: 50);
  var frames = 0;
  for (var passed = Duration.zero; passed < time; passed += step) {
    await tester.binding.delayed(step);
    if (!tester.binding.hasScheduledFrame) continue;
    frames++;
    await tester.pump();
  }
  return frames;
}

/// Runs [body] and calls [onBuild] with every widget that is built meanwhile.
Future<void> watchingBuilds(
  void Function(Widget widget) onBuild,
  Future<void> Function() body,
) async {
  final before = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, _) => onBuild(e.widget);
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = before;
  }
}
