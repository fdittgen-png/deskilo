// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the choices a BI visual's saved design names (sort, number
// format, palette, a line's axis, the click interaction), decoded once for
// the editor's words. The saved design keeps the text; a value this app does
// not know reads as the default the editor already showed for it.

/// How a visual orders its values.
enum BiVisualSort {
  /// The source order; also any value this app does not know.
  natural('natural'),
  valueDesc('value_desc'),
  valueAsc('value_asc');

  const BiVisualSort(this.wire);

  /// The value the saved design stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [natural].
  static BiVisualSort fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return natural;
  }
}

/// How a visual prints its numbers.
enum BiVisualFormat {
  /// Chosen from the measure; also any value this app does not know.
  auto('auto'),
  number('number'),
  percent('percent'),
  currency('currency');

  const BiVisualFormat(this.wire);

  /// The value the saved design stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [auto].
  static BiVisualFormat fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return auto;
  }
}

/// A visual's colours.
enum BiVisualPalette {
  /// The app's tokens; also any value this app does not know.
  standard('standard'),
  contrast('contrast'),
  mono('mono');

  const BiVisualPalette(this.wire);

  /// The value the saved design stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [standard].
  static BiVisualPalette fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return standard;
  }
}

/// Where a line chart's value axis starts.
enum BiVisualAxis {
  /// At zero; also any value this app does not know.
  zero('zero'),
  fit('fit');

  const BiVisualAxis(this.wire);

  /// The value the saved design stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [zero].
  static BiVisualAxis fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return zero;
  }
}

/// What a click on a visual does.
enum BiVisualInteraction {
  filter('filter'),
  /// Nothing; also any value this app does not know.
  none('none');

  const BiVisualInteraction(this.wire);

  /// The value the saved design stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [none].
  static BiVisualInteraction fromWire(String? raw) {
    for (final v in values) {
      if (v.wire == raw) return v;
    }
    return none;
  }
}
