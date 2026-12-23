// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured prices of a line editor pumped on its own: one list price per unit, answered at once.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:flutter/widgets.dart';

/// A pricing that answers [byUnit]'s price for the unit asked for, none for another; [context] is the editor's and
/// [changed] rebuilds it.
LinePricing unitLinePrices(Map<String, String> byUnit, {required BuildContext Function() context, required VoidCallback changed}) => LinePricing(
  read: (question) async => switch (byUnit[question.unit]) {
    final price? => ConfiguredLinePrice(unitPrice: price, price: LinePrice(LinePriceSource.list, listUnitPrice: price)),
    null => const ConfiguredLinePrice(price: LinePrice.none),
  },
  document: () => (memberId: null, onDate: null, currency: null, discount: null),
  format: () => appFormatOf(context()),
  currency: 'EUR',
  changed: changed,
);
