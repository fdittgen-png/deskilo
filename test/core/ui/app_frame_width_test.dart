// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the destinations a person moves between (Reserve, Calendar,
// Alerts, Members, Finances) share one column width; only canvas screens are
// wider, and a prefix never matches a longer word (`/discover` is not
// `/discover-availability`).
import 'package:deskilo/core/ui/app_frame.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the bar destinations share the reading column', () {
    for (final path in [
      '/reserve', '/calendar', '/messages', '/events', '/directory', '/money',
    ]) {
      expect(frameWidthFor(path), kReadingColumnMaxWidth, reason: path);
    }
  });

  // #3619 — the workspace's canvases (/editor, /kiosk) are work pages now:
  // the wide frame is left to the public canvas. #4795 slice 9 — Me left the
  // frame: its routes declare the shell measure (page_measure_test).
  test('the public canvas keeps the wide frame, children included', () {
    for (final path in ['/discover', '/discover/workspace']) {
      expect(frameWidthFor(path), kAppFrameMaxWidth, reason: path);
    }
    expect(frameWidthFor('/me'), kReadingColumnMaxWidth);
  });

  test('a longer word is not the prefix', () {
    expect(frameWidthFor('/discover-availability'), kReadingColumnMaxWidth);
    expect(frameWidthFor('/messages'), kReadingColumnMaxWidth);
    expect(frameWidthFor('/members'), kReadingColumnMaxWidth);
    expect(frameWidthFor('/editorial'), kReadingColumnMaxWidth);
  });
}
