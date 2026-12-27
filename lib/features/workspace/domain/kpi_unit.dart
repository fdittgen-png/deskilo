// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4418 -- the unit a KPI's value is counted in (a contract's `unit`).
enum KpiUnit {
  count('count'),
  currencyMinor('currency_minor'),
  days('days'),
  minutes('minutes'),
  percent('percent');

  const KpiUnit(this.wire);

  /// The value a KPI contract carries.
  final String wire;

  /// [raw] as a named unit; null: one this build does not know.
  static KpiUnit? fromWire(String raw) {
    for (final u in values) {
      if (u.wire == raw) return u;
    }
    return null;
  }
}
