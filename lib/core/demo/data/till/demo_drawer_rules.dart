// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4511, #4530, #4631 -- the Demo drawer's pure rules, no state: the seeded tills and till categories, the
// refusal in the server's words, the notes and coins a save names, a count checked against the till's notes and coins,
// a till's settings applied, and the numbered report of a day's closed sessions.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show cashValuesOf, tillCashValues;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../demo_names.dart';
import 'demo_till_domain.dart';

/// #4530 -- the Demo shop's till categories, the shelves its items sit on (demo_stock_ledger.dart names them by code).
const List<TillCategory> demoDrawerCategories = [
  TillCategory(code: 'coffee', name: 'Coffee', position: 10),
  TillCategory(code: 'fresh', name: 'Fresh', position: 20),
  TillCategory(code: 'gifts', name: 'Gifts', position: 30),
];

/// The Demo business's tills as a visitor finds them.
/// #4819 -- named in the language the Demo was entered in.
List<DrawerTill> get demoDrawerTills => [
  DrawerTill(id: 'demo-till-front', name: DemoNames.of(DemoName.frontCounter), active: true),
  DrawerTill(id: 'demo-till-market', name: DemoNames.of(DemoName.marketStall), active: true),
  // #4448 -- laid out with the Bakery template, a keypad and a calculator (demo_till_layouts.dart)
  DrawerTill(id: 'demo-till-bakery', name: DemoNames.of(DemoName.bakeryCounter), active: true),
];

/// The server's refusal: its SQLSTATE as the code, its words as the message, its reason and facts as the details.
PostgrestException demoDrawerRefused(
  String code,
  String message, {
  String? reason,
  Map<String, Object?> more = const {},
}) => PostgrestException(
  message: message,
  code: code,
  details: reason == null ? null : jsonEncode({'reason': reason, ...more}),
);

/// #4631 -- the notes and coins a save names in [currency], as the server keeps them: none sent is no change (the outer
/// null), an empty list every current one of the currency (null); a value the currency has no note or coin of is refused.
({List<int>? values})? demoDrawerDenominations(
  String currency,
  List<int>? sent,
) {
  if (sent == null) return null;
  final current = cashValuesOf(currency);
  for (final v in sent) {
    if (!current.contains(v)) {
      throw demoDrawerRefused(
        DkCode.dkl02,
        'a value the currency has no note or coin of',
        reason: 'denomination',
      );
    }
  }
  return (
    values: sent.isEmpty
        ? null
        : [
            for (final v in current)
              if (sent.contains(v)) v,
          ],
  );
}

/// [till] with the settings a save names; what it leaves out stays.
DrawerTill demoDrawerSettled(
  DrawerTill till,
  TillSettingsEdit settings,
  ({List<int>? values})? picked,
) => till.withSettings(
  denominations: picked == null ? null : () => picked.values,
  receiptOffer: settings.receiptOffer == null
      ? null
      : () => settings.receiptOffer!.to,
  drawerTransport: settings.drawerTransport == null
      ? null
      : () => settings.drawerTransport!.to,
);

/// #4511 (0997) -- a count names only [till]'s notes and coins in [currency]; a currency not listed takes any value.
void demoDrawerCountedInTill(
  String currency,
  DrawerTill? till,
  Denominations? counted,
) {
  final values = tillCashValues(currency, till?.denominations);
  if (counted == null || values.isEmpty) return;
  for (final v in counted.counts.keys) {
    if (!values.contains(v)) {
      throw demoDrawerRefused(
        DkCode.dkl02,
        'a value this till has no note or coin of',
        reason: 'denomination',
      );
    }
  }
}
