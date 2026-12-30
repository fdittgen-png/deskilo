// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refuses to close card sales with a movement, or to take that
// back, read once from the detail of the refusal. The words are chosen from
// these values (money_refusal_words.dart), never from the server's own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../../core/trace/trace_logger.dart';

/// Why closing card sales, or taking it back, was refused.
enum TillCardsRefusal {
  /// A chosen day changed, or somebody else closed it.
  changed,

  /// The movement brought more than the chosen days.
  tooMuch,

  /// It brought less, and nobody said why.
  difference,

  /// No day was chosen.
  noDays,

  /// The category for bank charges is not in use.
  noBankCharges,

  /// The movement is in another currency than the tills.
  otherCurrency,

  /// Money that left the account pays no card sales.
  moneyOut,

  /// Somebody decided the movement meanwhile.
  notOpen,

  /// The movement is matched to the refund of a supplier.
  supplierRefund,

  /// The movement carries no card sales any more.
  nothingToTakeBack,

  /// The movement is dated inside a closed period of the books.
  closedPeriod,
}

/// [details] (the refusal's JSON detail) read as a [TillCardsRefusal]; null when it says none of them.
TillCardsRefusal? tillCardsRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'till cards refusal');
    if (r.stringOrNull('what') == 'till_cards') return TillCardsRefusal.closedPeriod;
    return switch ((r.stringOrNull('field'), r.stringOrNull('reason'))) {
      ('card_days', 'changed') => TillCardsRefusal.changed,
      ('card_days', 'too_much') => TillCardsRefusal.tooMuch,
      ('card_days', 'difference') => TillCardsRefusal.difference,
      ('card_days', 'required') => TillCardsRefusal.noDays,
      ('fee', 'no_bank_charges') => TillCardsRefusal.noBankCharges,
      ('currency', 'not_the_tills') => TillCardsRefusal.otherCurrency,
      ('line', 'money_out') => TillCardsRefusal.moneyOut,
      ('line', 'not_open') => TillCardsRefusal.notOpen,
      ('line', 'supplier_refund') => TillCardsRefusal.supplierRefund,
      ('line', 'no_card_days') => TillCardsRefusal.nothingToTakeBack,
      _ => null,
    };
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'the detail of a card sales refusal was not read', error: e, stackTrace: st);
    return null;
  }
}
