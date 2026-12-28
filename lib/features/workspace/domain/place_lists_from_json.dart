// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists of a configuration that name a place of the plan. A file replaces the plan after its configuration, so these
// lists are read out of it and arrive once the plan stands.

/// The lists that name a place of the plan.
const _placeLists = ['price_rule_lines', 'price_rule_fallbacks', 'space_rental_fees'];

/// The lists of [configuration] that name a place.
Map<String, Object?> _placeListsOf(Map<String, Object?> configuration) => {
      if (configuration['tables'] case final Map<Object?, Object?> tables)
        for (final name in _placeLists)
          if (tables[name] case final List<Object?> rows) name: rows,
    };

/// [configuration] with the word that its plan arrives after it, where a list of it waits for the plan.
Map<String, Object?> configurationBeforeThePlan(Map<String, Object?> configuration) =>
    _placeListsOf(configuration).isEmpty ? configuration : {...configuration, 'plan_follows': true};

/// What is left of [configuration] for the time after its plan: only the lists that name a place, with the currency and
/// the country they are stated in; null where it has none.
Map<String, Object?>? configurationAfterThePlan(Map<String, Object?> configuration) {
  final lists = _placeListsOf(configuration);
  if (lists.isEmpty) return null;
  final business = configuration['workspace'];
  return {
    'workspace': {
      if (business is Map)
        for (final key in const ['currency_code', 'country_code'])
          if (business[key] case final Object stated) key: stated,
    },
    'tables': lists,
  };
}
