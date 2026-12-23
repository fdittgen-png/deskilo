// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seam between a credit note and the stock: the places credited goods can
// be put at belong to the stock feature, and the credit note only asks here for
// them. The composition root (lib/app/feature_sheets_wiring.dart) hands the
// stock's answer over.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A place goods can be put at: its id and its name as the stock's lists show it.
typedef CreditGoodsPlace = ({String id, String name});

/// Reads the places credited goods can be put at.
abstract interface class CreditGoodsPlaces {
  /// The active places of the business [workspaceId], followed by [ref].
  AsyncValue<List<CreditGoodsPlace>> watch(WidgetRef ref, String workspaceId);

  /// Reads them again after a failure.
  void readAgain(WidgetRef ref, String workspaceId);
}

/// The stock's answer, or null where no stock is wired in: the places then
/// read as not available.
final creditGoodsPlacesProvider = Provider<CreditGoodsPlaces?>((_) => null);
