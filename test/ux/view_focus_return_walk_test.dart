// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The keyboard comes back to the app while a page is being replaced: in a
// browser with the accessibility tree on, the frame that draws the next page
// also moves the browser's keyboard, and the platform says so before the frame
// is over. Walked from the setup guide to the settings of the business and
// its features, at the desk.
import 'dart:io';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:deskilo/core/navigation/view_focus_after_frame.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/screens/desk_calendar.dart' show goTo;
import 'desk_walk_kit.dart';

/// Whether a control of the focus tree has already left the page.
bool _holdsRemovedControls() => FocusManager.instance.rootScope.descendants.any(
  (node) => !(node.context! as Element).debugIsActive,
);

/// The platform says the app lost the keyboard and took it again.
void _loseAndTake(WidgetTester tester) {
  for (final state in [ViewFocusState.unfocused, ViewFocusState.focused]) {
    tester.platformDispatcher.onViewFocusChange!(
      ViewFocusEvent(
        viewId: tester.view.viewId,
        state: state,
        direction: ViewFocusDirection.forward,
      ),
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the keyboard has a place on a page that was being drawn when '
      'the window took it back', (tester) async {
    final semantics = tester.ensureSemantics();
    installViewFocusAfterFrame(tester.binding);
    addTearDown(
      () => tester.binding.platformDispatcher.onViewFocusChange =
          tester.binding.handleViewFocusChanged,
    );
    await openWalkPage(tester, '/setup', const Size(1440, 900));

    // Told at the moment a browser is: as the frame hands over its
    // accessibility tree, before the framework has let go of the last page.
    var amongRemoved = 0;
    void duringTheFrame() {
      expect(
        tester.binding.schedulerPhase,
        SchedulerPhase.persistentCallbacks,
      );
      if (_holdsRemovedControls()) amongRemoved++;
      _loseAndTake(tester);
    }

    final tree = tester.binding.renderViews.single.owner!.semanticsOwner!;
    for (final page in ['/workspace-settings', '/features']) {
      amongRemoved = 0;
      tree.addListener(duringTheFrame);
      await goTo(tester, page);
      tree.removeListener(duringTheFrame);

      expect(tester.takeException(), isNull, reason: page);
      expect(
        amongRemoved,
        greaterThan(0),
        reason: '$page: a frame held controls of the page before',
      );
      final manager = FocusManager.instance;
      expect(
        manager.primaryFocus,
        isNot(manager.rootScope),
        reason: '$page: the keyboard is on the page',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(manager.primaryFocus, isNot(isA<FocusScopeNode>()), reason: page);
      expect(
        manager.primaryFocus!.context!.findRenderObject()!.attached,
        isTrue,
        reason: '$page: Tab reaches a control that is shown',
      );
    }

    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  test('the app starts with it', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('  installViewFocusAfterFrame('));
  });
}
