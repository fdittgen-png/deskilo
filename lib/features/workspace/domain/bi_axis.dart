// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The upright axis of an evolution chart, one for the page and for paper: its lowest, its middle and its highest line. A
// chart of things that are counted has whole numbers on all three, since half a booking is no booking; the lines are drawn
// where their numbers are, never beside them.
//
// Pure Dart.
library;

import 'dart:math' as math;

import 'bi_analysis.dart';

/// The ends of the axis of one evolution.
class BiAxis {
  const BiAxis._(this.low, this.high);

  /// The axis over the known points of [series] and the likely range of [forecast], from nothing up; null where no point is
  /// known. [headroom] is the share of the range left free above the highest point. With [whole] every line is a whole
  /// number.
  static BiAxis? of(BiSeries series, BiForecast? forecast, {required bool whole, double headroom = 0}) {
    final values = [
      for (final p in series.points) ?p.value?.toDouble(),
      for (final f in forecast?.points ?? const <BiForecastPoint>[]) ...[f.low, f.high],
    ];
    if (values.isEmpty) return null;
    final low = math.min(0.0, values.reduce(math.min));
    final top = values.reduce(math.max);
    final high = top <= low ? low + 1 : top;
    final range = (high - low) * (1 + headroom);
    if (!whole) return BiAxis._(low, low + range);
    final from = low.floorToDouble();
    return BiAxis._(from, from + 2 * _wholeStep((low + range - from) / 2));
  }

  final double low;
  final double high;

  /// The numbers the axis says, from the lowest line up.
  List<double> get ticks => [low, (low + high) / 2, high];

  /// The next whole number from [least] up that is easy to read: 1 to 6, 8, and those by ten, a hundred and so on.
  static double _wholeStep(double least) {
    for (var ten = 1.0; ; ten *= 10) {
      for (final step in const [1, 2, 3, 4, 5, 6, 8]) {
        if (step * ten >= least) return step * ten;
      }
    }
  }
}
