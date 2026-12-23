// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The texts a table's column is measured by, so that what stands in it is read whole.

/// The longer line of [sentence] where it is broken once, at the space that keeps that line shortest: what a column has
/// to be wide enough for when the sentence may stand on two lines.
String twoLineSample(String sentence) {
  final words = sentence.split(' ');
  var best = sentence;
  for (var i = 1; i < words.length; i++) {
    final lines = [words.take(i).join(' '), words.skip(i).join(' ')];
    final longer = lines.first.length > lines.last.length ? lines.first : lines.last;
    if (longer.length < best.length) best = longer;
  }
  return best;
}

/// The longest of [values], the sample its column is measured by; null when there is none.
String? widestSample(Iterable<String> values) =>
    values.fold<String?>(null, (widest, v) => v.length > (widest?.length ?? 0) ? v : widest);
