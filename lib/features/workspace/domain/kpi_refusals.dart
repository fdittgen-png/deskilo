// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a figure cannot be shown: refused, not to be computed, or of another meaning than this app knows.

/// The server refused: the reader may not see this KPI here.
class KpiForbidden implements Exception {
  const KpiForbidden();
}

/// The KPI could not be computed (no backend, the demonstration, an
/// error). Never a zero in disguise.
class KpiUnavailable implements Exception {
  const KpiUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'KpiUnavailable: $reason';
}

/// The server answered another version, unit, date basis or coverage of
/// the metric: the figure would mean something else. Never retried.
class KpiIncompatible extends KpiUnavailable {
  const KpiIncompatible() : super('incompatible_metric');
}
