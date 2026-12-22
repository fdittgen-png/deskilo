// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The discount on a whole order, in percent: what is one, how it is written, and the most the business allows. What it
// makes of each line's price is the server's to say.
import 'package:meta/meta.dart';

import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';

/// The setting that holds the largest discount an order may have.
@visibleForTesting
const orderDiscountMostKey = 'sales.max_order_discount_percent';

/// The largest discount, in percent, the business allows on an order; the registry's default until it sets one.
int orderDiscountMost(SettingsSet? settings) =>
    settings != null && settings.definitions.containsKey(orderDiscountMostKey)
    ? settings.read<int>(orderDiscountMostKey)
    : SettingDefaults.salesMaxOrderDiscountPercent;

/// Zero to a hundred with at most two decimals, as the server reads it.
final _shape = RegExp(r'^(100(\.0{1,2})?|\d{1,2}(\.\d{1,2})?)$');

/// [text] as the server keeps a discount, decimal text without trailing zeros ("12.50" is "12.5"); null when it is none.
String? orderDiscountOf(String text) => _shape.hasMatch(text) ? '${num.parse(text)}'.replaceFirst(RegExp(r'\.0$'), '') : null;

/// What is wrong with a discount typed on an order.
enum OrderDiscountProblem {
  /// It is no percentage from 0 to 100 with at most two decimals.
  shape,

  /// It is above the most the business allows.
  aboveMost,
}

/// What is wrong with the discount [text] (decimal text; empty: none) where at most [most] percent is allowed; null when
/// nothing is. The one the order was [confirmed] with stays allowed, as on the server.
OrderDiscountProblem? orderDiscountProblem(String text, {required int most, String? confirmed}) {
  if (text.isEmpty) return null;
  final discount = orderDiscountOf(text);
  if (discount == null) return OrderDiscountProblem.shape;
  return num.parse(discount) > most && discount != confirmed ? OrderDiscountProblem.aboveMost : null;
}

/// The largest discount the business allows, as the server's refusal names it (`discount_percent:<most>`) among [facts];
/// null when it names none.
num? orderDiscountMostRefused(List<String> facts) {
  for (final fact in facts) {
    if (fact.startsWith(_mostFact)) return num.tryParse(fact.substring(_mostFact.length));
  }
  return null;
}

const _mostFact = 'discount_percent:';
