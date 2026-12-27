// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4404 -- the Demo's stock place ids, written once. Every Demo fake and seed names a place through these; no
/// file declares its own copy of a place id.
abstract final class DemoStockPlace {
  static const main = 'demo-place-main';

  /// The cupboard that stands in the yoga studio.
  static const cupboard = 'demo-place-cupboard';
  static const shelf = 'demo-place-shelf';
  static const eyeShelf = 'demo-place-eye-shelf';
  static const sales = 'demo-place-sales';
  static const back = 'demo-place-back';
  static const aisle = 'demo-place-aisle';
  static const bay = 'demo-place-bay';
  static const branch = 'demo-place-branch';
  static const depot = 'demo-place-depot';
  static const depotBack = 'demo-place-depot-back';
  static const transit = 'demo-place-transit';
  static const supplier = 'demo-place-supplier';

  /// Where the goods come from that were on the shelves before the stock was kept here.
  static const opening = 'demo-place-opening';

  /// Goods sold on an invoice go there (#4433).
  static const customer = 'demo-place-customer';
  static const loss = 'demo-place-loss';
}
