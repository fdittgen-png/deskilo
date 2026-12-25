// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way to the page that brings records from the files of another system, for the pages of other features. They do not
// know who may bring what: the app says it (lib/app/take_on_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a page wants to bring from a file.
enum FromFile {
  /// Whatever the person may bring.
  anything,

  /// Customers.
  customers,

  /// Suppliers.
  suppliers,

  /// Items of the stock.
  items,
}

/// The address of the page that brings records from a file, with those the page asks for in sight; null for whoever may
/// not bring them, and while the function is off.
final fromFilePageProvider = Provider.family<String?, FromFile>((ref, records) => null);
