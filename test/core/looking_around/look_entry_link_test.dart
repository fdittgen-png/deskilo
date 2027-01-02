// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a link that is a way in of its own is never taken over by what the tab was in before, a Demo or a visit that ended.
import 'package:deskilo/core/demo/demo_reload_marker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (link, isEntry) in [
    ('/onboarding?join=1&code=x', true),
    ('/auth?code=x', true),
    ('/auth?error=x', true),
    ('/demo?space=pezenas', true),
    ('deskilo://join/x', true),
    ('/onboarding', false),
    ('/auth', false),
    ('/reservations', false),
    ('/res/1', false),
  ]) {
    test('$link ${isEntry ? 'is a way in' : 'is a page like any other'}', () {
      final asked = Uri.parse(link);
      expect(isEntryLink(asked), isEntry);
      expect(needsDemoReloadEntry(DemoReloadMarkerState.armed, asked), !isEntry);
      expect(needsDemoReloadEntry(DemoReloadMarkerState.absent, asked), isFalse);
    });
  }
}
