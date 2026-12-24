// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Eight hues that tell things of one kind apart: businesses, classes, people, rooms. A thing keeps its hue on every page
// and every device, for it comes from its id and not from its place in a list. The hue only helps the eye: words beside
// it always say which thing it is.
import 'package:flutter/material.dart';

abstract final class EntityHues {
  static const List<Color> light = [
    Color(0xFF3454D1),
    Color(0xFF0F7B6C),
    Color(0xFFB4540A),
    Color(0xFFC2185B),
    Color(0xFF6D3FE0),
    Color(0xFF2E7D32),
    Color(0xFF8D5A00),
    Color(0xFF00737D),
  ];

  static const List<Color> dark = [
    Color(0xFF8FA6FF),
    Color(0xFF5FD3C1),
    Color(0xFFF0A85E),
    Color(0xFFF48FB1),
    Color(0xFFB9A3FF),
    Color(0xFF81C784),
    Color(0xFFE0B654),
    Color(0xFF5FD4E0),
  ];

  static Color of(Brightness brightness, String id) => (brightness == Brightness.dark ? dark : light)[indexOf(id)];

  /// The place of [id] among the hues. A hash of its own: [String.hashCode] may differ between runs on the web.
  static int indexOf(String id) {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash % light.length;
  }
}
