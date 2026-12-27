// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4479 -- the VAT rates an item is under: the one it is SOLD under and the one it is BOUGHT under, its own or its group's, by item id.
// A line that names an item starts from them. The composition root wires it from the stock's item groups (the money feature never imports
// the stock); with nothing wired no item has one and a line starts from the business's default.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The sale and purchase rate of each item that has one, by item id.
final itemRatesInForceProvider = FutureProvider.autoDispose.family<Map<String, ({String? sale, String? purchase})>, String>((ref, workspaceId) async => const {}, name: 'itemRatesInForceProvider');
