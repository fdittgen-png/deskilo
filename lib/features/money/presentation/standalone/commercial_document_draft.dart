// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote, an order and a standalone invoice hold while they are written: the subject, two dates, the buyer's reference
// and order, optional notes, the lines and the delivery charges.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../domain/line_numbering.dart';
import '../../domain/standalone_invoice.dart';
import 'document_charges.dart';
import 'numbered_lines.dart';
import 'standalone_line_form.dart';

/// What a commercial document holds while it is composed. The dates are what the person set: null until they do, so a screen
/// proposes its own default (the business's day, the payment term, the validity) and shows it.
class CommercialDocumentDraft {
  final reference = TextEditingController();
  final order = TextEditingController();
  final notes = TextEditingController();
  final List<StandaloneLineForm> lines = [StandaloneLineForm()];

  /// The delivery charges, which stand in a block of their own and are lines of the document for the server.
  final charges = DocumentCharges();

  /// The customer the document is made out to.
  String? subject;

  /// Told that another customer is chosen, for the form that keeps something of the one before beside this draft.
  void Function()? onOtherCustomer;

  /// The part of the delivery term that stopped the last save, by the server's name for it; null for none.
  String? termRefused;

  /// Tells the lines that the document goes to [customer]: another one than before is asked anew who owes the VAT of a
  /// building abroad, and what only the customer before had is dropped.
  void customerChosen(String? customer) {
    if (customer == subject) return;
    onOtherCustomer?.call();
    for (final line in lines) {
      line.askPlaceAnew();
    }
  }

  /// The first date (the service date of an invoice, the issue date of a quote) and the last (the due date, the validity), as set.
  DateTime? startDate;
  DateTime? endDate;

  /// #4712 -- the payment-term profile the document names; null: the customer's.
  String? termsProfileId;

  /// #4996 -- the step of the line numbers of a quotation or an order (`numbered_lines.dart`); null: the lines carry none.
  int? numberStep;

  /// #4996 -- the lines the last insert or move renumbered to make room: each one's number before and after.
  List<({String from, String to})> renumbered = const [];

  /// Whether the lines showed days of their own: once they did they go on, so that no field leaves a day half typed.
  bool _daysShown = false;

  /// Whether each line shows its own day beside [ofDocument], the day of the whole document: none is set there, and a
  /// line has one.
  bool showsDays(DateTime? ofDocument) =>
      _daysShown = ofDocument == null && (_daysShown || lines.any((line) => line.requestedOn != null));

  /// How many rentals the last change of the customer took off the document (`rental_line_card.dart`).
  int rentalsTakenOff = 0;

  /// The first date as shown: the one set, else [today].
  DateTime startOn(DateTime today) => startDate ?? today;

  /// The last date as shown: the one set, else the one [proposed] for the first date shown (the payment term, the validity).
  DateTime endOn(DateTime today, DateTime Function(DateTime start) proposed) => endDate ?? proposed(startOn(today));

  /// What was typed in the reference, the order and the notes, trimmed.
  String get referenceText => reference.text.trim();
  String get orderText => order.text.trim();
  String get notesText => notes.text.trim();

  /// Gives the lines the identities the server kept for them, so the next save keeps them.
  void takeLineIds(List<StandaloneLine> answered) {
    // no line at all: the document could not be read again, and the charges stay as they are
    final saved = answered.isEmpty ? answered : charges.take(answered);
    // #4996 -- numbered lines come back in the order of their numbers: matched by number, not by position
    if (numberStep != null && takeLineIdsByNumber(lines, saved)) return;
    attachLineIds(lines, saved);
  }

  /// Replaces the lines with [from] (one empty line when there are none), their numbers as typed under [locale].
  void replaceLines(List<StandaloneLine> from, {String locale = 'en'}) {
    for (final l in lines) {
      l.dispose();
    }
    _daysShown = false;
    final own = charges.take(from);
    lines
      ..clear()
      ..addAll([for (final line in own) StandaloneLineForm(from: line, locale: locale), if (own.isEmpty) StandaloneLineForm()]);
  }

  /// Takes line [index] out; a document always keeps one line to write in.
  void removeLine(int index) {
    lines.removeAt(index).dispose();
    if (lines.isEmpty) lines.add(StandaloneLineForm());
  }

  /// Gives every line [day], the document's own day wanted, as the server stores them while it is set; null changes
  /// none, so a day cleared later leaves each line the one it had.
  void giveLinesDay(DateTime? day) {
    if (day == null) return;
    for (final line in lines) {
      line.requestedOn = day;
    }
  }

  /// The lines as the composer sends them, the delivery charges after them.
  List<StandaloneLine> toLines(BuildContext context) => [
    for (final l in lines) l.toLine(context),
    ...charges.toLines(appFormatOf(context).locale, {for (final l in lines) ?lineNumberValue(l.lineNo.text.trim())}),
  ];

  void dispose() {
    reference.dispose();
    order.dispose();
    notes.dispose();
    charges.dispose();
    for (final l in lines) {
      l.dispose();
    }
  }
}
