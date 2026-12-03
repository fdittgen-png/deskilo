// SPDX-License-Identifier: AGPL-3.0-or-later

/// #1916, #4418 -- whether a member acts as a business or a consumer
/// customer: the capacity decides which payment clauses an invoice prints.
enum CustomerCapacity {
  business,
  consumer;

  /// [wire] as a named capacity; null: not stated, or one this build does
  /// not know.
  static CustomerCapacity? fromWire(String? wire) =>
      wire == null ? null : values.asNameMap()[wire];
}
