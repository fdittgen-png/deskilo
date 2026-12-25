// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whatever lists a place on My places stands in the same columns at the desk: my own places, the other houses of an
// organisation and the places of a linked server. One under the other on a phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ux/me_reached_states.dart';
import '../../ux/me_screens.dart';

/// Shows the state [state] of the page [id] in a window of [size].
Future<void> _show(WidgetTester tester, String id, String state, Size size) async {
  final screen = meReachedScreens.singleWhere((s) => s.id == id);
  await pumpMeScreen(tester, screen, screen.states[state]!(), size: size);
}

void main() {
  testWidgets('a house to ask is as wide as a place of the person', (tester) async {
    await _show(tester, 'spaces · houses', 'one to ask', const Size(1440, 900));
    expect(tester.getSize(find.byKey(const ValueKey('me-other-house-milan'))).width, lessThan(600));
    await _show(tester, 'spaces · houses', 'one to ask', const Size(390, 844));
    expect(tester.getSize(find.byKey(const ValueKey('me-other-house-milan'))).width, greaterThan(340));
  });

  testWidgets('the places of a linked server stand beside each other', (tester) async {
    await _show(tester, 'spaces · linked servers', 'one does not answer', const Size(1440, 900));
    expect(tester.getTopLeft(find.text('COWORKONTI')).dy, tester.getTopLeft(find.text('Atelier des Tanneurs')).dy);
    await _show(tester, 'spaces · linked servers', 'one does not answer', const Size(390, 844));
    expect(
      tester.getTopLeft(find.text('COWORKONTI')).dy,
      lessThan(tester.getTopLeft(find.text('Atelier des Tanneurs')).dy),
    );
  });
}
