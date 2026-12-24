// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/painting.dart';

/// The few distances and corners the guide's widgets share. Colours and text
/// styles come from the host's theme.
abstract final class GuideSizes {
  /// Above and below a counter in its badge.
  static const double hairline = 1;

  /// Between two lines that belong together.
  static const double tight = 4;

  /// Beside a counter in its badge.
  static const double counterInset = 5;

  /// Between two parts of the pane, and between the pane and the screen.
  static const double gap = 8;

  /// Between the pane's edge and what it holds.
  static const double inset = 12;

  /// The corners of a notice and of a badge.
  static const BorderRadius noticeCorners = BorderRadius.all(
    Radius.circular(8),
  );

  /// The corners of the ring and of the menu.
  static const BorderRadius ringCorners = BorderRadius.all(Radius.circular(12));

  /// The corners of the pane.
  static const BorderRadius paneCorners = BorderRadius.all(Radius.circular(16));
}
