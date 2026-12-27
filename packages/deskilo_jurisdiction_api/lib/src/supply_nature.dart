// SPDX-License-Identifier: AGPL-3.0-or-later

/// What a line without VAT sells, as far as a national format must know it to name the reason. The VAT category cannot say
/// it: a reverse charge may be a service that follows the customer, or work on a building in another country.
enum SupplyNature {
  /// A service, or a line that does not say what it sells.
  service,

  /// Goods. An export of goods is no service outside the country.
  goods,

  /// Work on a building abroad, its materials with it: taxed where the building stands, whoever the customer is.
  workAbroad,
}
