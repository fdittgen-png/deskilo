// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an entry of a customer's account says, in the language of the reader: from the facts kept with it or, for an entry
// written before there were any, from the English text the server stored. The stored row itself is never changed.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'ledger_facts_from_json.dart';

/// The sentences for the entries the server writes by itself.
class LedgerWords {
  const LedgerWords({required this.creditKept, required this.tillPayment});

  /// The sentences of a document, in its own language.
  LedgerWords.ofDocument(ReportStrings strings) : this(creditKept: strings.creditKept, tillPayment: strings.tillPayment);

  /// A credit kept for the customer, by the number of the document it comes from.
  final String Function(String number) creditKept;

  /// An invoice paid at the till, by the number of the receipt and of the invoice.
  final String Function(String number, String invoice) tillPayment;

  /// The text of [entry]; '' when it has none.
  String of(LedgerEntry entry) =>
      fromFacts(entry.textFacts) ??
      stored(entry.description, category: entry.kind == LedgerKind.credit ? entry.category.name : '');

  /// The sentence of [facts]; null for facts of another kind, or whose values cannot be read.
  String? fromFacts(Map<String, Object?>? facts) {
    final said = ledgerFactsFromJson(facts);
    return switch (said?.kind) {
      creditKeptKind => _noted(creditKept(said!.number), said.note),
      tillPaymentKind when said!.invoice != null => tillPayment(said.number, said.invoice!),
      _ => null,
    };
  }

  /// The stored [description] of a credit entry of [category] as its sentence where it is one the server wrote, else
  /// as it is. Only the category the server wrote it under is looked at: what a person typed stays theirs.
  String stored(String description, {required String category}) {
    if (category == LedgerCategory.adjustment.name) {
      final kept = _keptCredit.firstMatch(description);
      if (kept != null) return _noted(creditKept(kept.group(1)!), kept.group(2) ?? '');
    }
    if (category == LedgerCategory.payment.name) {
      final till = _paidAtTill.firstMatch(description);
      if (till != null) return tillPayment(till.group(1)!, till.group(2)!);
    }
    return description;
  }

  /// The kinds the server names in the facts of an entry.
  static const creditKeptKind = 'credit_kept', tillPaymentKind = 'till_payment';

  static final _keptCredit = RegExp(r'^Credit note (\S+)(?: — (.+))?$', dotAll: true);
  static final _paidAtTill = RegExp(r'^Till payment (\S+) of invoice (\S+)$');

  /// [text] with the [note] somebody wrote behind it.
  static String _noted(String text, String note) => note.isEmpty ? text : '$text — $note';
}
