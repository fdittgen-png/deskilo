// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules an issued document was made under, as its legal
// snapshot froze them (`legal_snapshot.tax_rules`). Today's tax reference is
// never read here, so a later refresh changes no document.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:meta/meta.dart';

/// One version of a rule a document read: whose it is, the first day of that
/// version and the day that chose it.
@immutable
sealed class FrozenTaxRule {
  const FrozenTaxRule({required this.country, required this.validFrom, required this.readOn});

  /// The ISO 3166 code of the country whose rule it is.
  final String country;

  /// The first day of the version.
  final DateTime validFrom;

  /// The day the version was looked up for: the issue day, or the tax point.
  final DateTime readOn;
}

/// The conditions a country sets for issuing an invoice, read on the issue day.
class FrozenIssuingRule extends FrozenTaxRule {
  /// An issuing rule of [country].
  const FrozenIssuingRule({required super.country, required super.validFrom, required super.readOn});
}

/// How one rate divides into the taxes it is made of, read on the tax point.
class FrozenRateRule extends FrozenTaxRule {
  /// The division of the rate of [percent] in [country].
  const FrozenRateRule({
    required this.percent,
    required super.country,
    required super.validFrom,
    required super.readOn,
  });

  /// The rate, in percent, as the snapshot names it.
  final double percent;
}

/// The rules [legalSnapshot] names, the issuing rule first; none for a
/// document older than the key.
///
/// The document must open and print whatever the key holds, so an entry that
/// lacks a country, a day or its rate is left out: a half-known rule would
/// say something the snapshot does not.
List<FrozenTaxRule> frozenTaxRulesOf(Map<String, Object?>? legalSnapshot) {
  final rules = _mapOf(legalSnapshot?['tax_rules']);
  final gate = _mapOf(rules['gate']);
  final components = _mapOf(rules['components']);
  return [
    ?_issuingRuleOf(_mapOf(gate['rule']), _dayOf(gate['on'])),
    if (components['rules'] case final List<Object?> rows)
      for (final row in rows) ?_rateRuleOf(_mapOf(row), _dayOf(components['on'])),
  ];
}

FrozenTaxRule? _issuingRuleOf(Map<Object?, Object?> row, DateTime? on) {
  final country = _countryOf(row);
  final from = _dayOf(row['valid_from']);
  if (country == null || from == null || on == null) return null;
  return FrozenIssuingRule(country: country, validFrom: from, readOn: on);
}

FrozenTaxRule? _rateRuleOf(Map<Object?, Object?> row, DateTime? on) {
  final country = _countryOf(row);
  final from = _dayOf(row['valid_from']);
  final percent = switch (row['percent']) {
    final num value => value.toDouble(),
    final String text => double.tryParse(text),
    _ => null,
  };
  if (country == null || from == null || on == null || percent == null || !percent.isFinite) return null;
  return FrozenRateRule(percent: percent, country: country, validFrom: from, readOn: on);
}

/// [raw] as an object, empty when it is anything else.
Map<Object?, Object?> _mapOf(Object? raw) => raw is Map ? raw : const {};

String? _countryOf(Map<Object?, Object?> row) => switch (row['country']) {
  final String code when code.trim().isNotEmpty => code.trim().toUpperCase(),
  _ => null,
};

/// The calendar day [raw] writes as `YYYY-MM-DD`, or null.
DateTime? _dayOf(Object? raw) {
  if (raw is! String) return null;
  final day = DateTime.tryParse(raw);
  // Dart rolls 30 February over into March; a day that does not read back as
  // it was written is no day.
  return day != null && isoDay(day) == raw ? day : null;
}
