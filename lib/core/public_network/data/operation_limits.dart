// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 -- the bounds a descriptor publishes for one operation (`limits`, schema OperationLimits), read from the
// operation entry the contract's codec already kept. A bound that is not a whole number is not one.

/// The published bounds of one decoded descriptor operation; empty when it publishes none.
Map<String, int> operationLimitsOf(Map<String, Object?> operation) => {
  for (final MapEntry(:key, :value)
      in (operation['limits'] as Map<String, Object?>? ?? const {}).entries)
    if (value is int) key: value,
};
