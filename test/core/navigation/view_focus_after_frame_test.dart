// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When the platform's reports about the keyboard reach the framework: at once
// between frames, after the frame when one is being drawn, always in the
// order they came.
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:deskilo/core/navigation/view_focus_after_frame.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A report that the view took ([state] focused) or lost the keyboard.
ViewFocusEvent _event(ViewFocusState state) => ViewFocusEvent(
  viewId: 0,
  state: state,
  direction: ViewFocusDirection.forward,
);

/// Runs [onPaint] in the middle of the frame that paints it.
class _InTheFrame extends CustomPainter {
  _InTheFrame(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_InTheFrame old) => true;
}

void main() {
  testWidgets('between frames a report is handed on at once', (tester) async {
    final heard = <ViewFocusState>[];
    ViewFocusAfterFrame(
      (event) => heard.add(event.state),
    ).report(_event(ViewFocusState.focused));
    expect(heard, [ViewFocusState.focused]);
  });

  testWidgets('the reports of a frame follow it, in their order, once', (
    tester,
  ) async {
    final heard = <(ViewFocusState, SchedulerPhase)>[];
    late final ViewFocusAfterFrame focus;
    focus = ViewFocusAfterFrame((event) {
      // One that arrives while these are handed on goes behind them.
      if (heard.isEmpty) focus.report(_event(ViewFocusState.unfocused));
      heard.add((event.state, tester.binding.schedulerPhase));
    });
    await tester.pumpWidget(
      CustomPaint(
        painter: _InTheFrame(() {
          focus
            ..report(_event(ViewFocusState.unfocused))
            ..report(_event(ViewFocusState.focused));
          expect(heard, isEmpty, reason: 'the frame is still being drawn');
        }),
      ),
    );
    const after = SchedulerPhase.postFrameCallbacks;
    expect(heard, [
      (ViewFocusState.unfocused, after),
      (ViewFocusState.focused, after),
      (ViewFocusState.unfocused, after),
    ]);
    await tester.pump();
    expect(heard, hasLength(3));
  });
}
