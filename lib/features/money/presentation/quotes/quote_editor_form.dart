// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The state of the quote editor: the working draft as it is typed, and what the last save or sending answered. The
// screen listens to it and draws.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../core/backend/open_requests.dart';
import '../../domain/customer_quote.dart';
import '../../domain/goods_abroad.dart' show GoodsHomeVatSaid;
import '../../domain/standalone_invoice.dart' show DocumentTerms;
import '../standalone/document_composer.dart' show CommercialDocumentDraft;
import '../standalone/line_asks.dart';
import '../standalone/numbered_lines.dart';

/// What the editor holds: the fields of the working draft, the quote and draft
/// version it edits (null until the first save of a new quote) and where the
/// save stands. A change tells its listeners; the screen rebuilds from it.
class QuoteEditorForm extends ChangeNotifier {
  QuoteEditorForm(this.quoteId) {
    // a VAT number is chosen among those of one customer
    doc.onOtherCustomer = () {
      if (handover.chosenVatId != null) handover = handover.withVatId(null);
    };
  }

  final doc = CommercialDocumentDraft();

  /// The day the customer wants the whole quote by; null: each line may have its own.
  DateTime? wantedOn;

  /// How the goods change hands and where they go.
  DocumentHandover get handover => _handover;
  DocumentHandover _handover = const DocumentHandover();
  set handover(DocumentHandover handover) {
    // another term is entered: what stopped the last save holds no longer
    if (handover.term != _handover.term) doc.termRefused = null;
    _handover = handover;
  }

  /// What was said about the home VAT of the quote's goods, as the server last answered.
  List<GoodsHomeVatSaid> goodsSaid = const [];
  String? quoteId;

  /// The save that makes a new quote, asked for again by its request while its answer is missing.
  final firstSave = FirstSave<QuoteDraftInput, QuoteSaved>((input) => input.content);
  int? version;
  int? revision;
  bool loaded = false;
  bool busy = false;
  String? said;

  /// The facts the last refusal named; the business's own can be entered from here.
  List<String> missing = const [];

  /// A save or a sending begins: what the one before it answered no longer stands.
  void start() {
    busy = true;
    said = null;
    missing = const [];
    notifyListeners();
  }

  /// The server refused with [answer]; [facts] are what it named as missing.
  void refused(String answer, List<String> facts) {
    busy = false;
    said = answer;
    missing = facts;
    notifyListeners();
  }

  /// What the last refusal named is entered: it no longer stands.
  void settled() {
    said = null;
    missing = const [];
    notifyListeners();
  }

  /// Tells the screen something changed.
  void changed() => notifyListeners();

  /// Takes the working draft of [quote] into the form (once), without telling
  /// anyone: it runs while the screen builds. A quote without a draft leaves
  /// the form waiting for one (#5837).
  void load(CustomerQuote quote, {String locale = 'en'}) {
    final draft = quote.draft;
    if (draft == null) return;
    loaded = true;
    doc
      ..subject = quote.subjectId
      ..startDate = draft.issuedOn
      ..endDate = draft.validUntil
      ..termsProfileId = draft.paymentTermProfileId;
    wantedOn = draft.header.requestedOn;
    handover = draft.header.handover;
    goodsSaid = draft.goodsAbroad?.said ?? const [];
    doc.reference.text = draft.buyerReference;
    doc.order.text = draft.purchaseOrder;
    doc.notes.text = draft.notes;
    version = draft.draftVersion;
    revision = draft.revision;
    doc.replaceLines(draft.lines, locale: locale);
    doc.charges.declined = draft.header.chargesDeclined;
    // #4996 -- the lines read in the order of their numbers; a line without one is numbered
    if (doc.numberStep case final step?) doc.startNumbering(step);
    doc.takeMissing(draft.missing, draft.lines);
  }

  /// The draft as the server takes it; [namesTerms] while the business keeps payment-term profiles (#4712).
  QuoteDraftInput? input(BuildContext context, {required bool namesTerms}) {
    final subject = doc.subject;
    if (subject == null) return null;
    return QuoteDraftInput(
      subjectId: subject,
      issuedOn: doc.startDate,
      validUntil: doc.endDate,
      buyerReference: doc.referenceText,
      purchaseOrder: doc.orderText,
      notes: doc.notesText,
      lines: doc.toLines(context),
      terms: namesTerms ? DocumentTerms(doc.termsProfileId) : null,
      header: QuoteHeader(requestedOn: wantedOn, handover: handover, chargesDeclined: doc.charges.declined),
    );
  }

  /// #4817 -- what the form held when it was last loaded or saved: leaving with anything else asks first.
  String _clean = '';

  /// The draft as it stands, to compare (a line's identity, which a save hands out, is not an edit).
  String _print(BuildContext context) {
    final i = input(context, namesTerms: true);
    if (i == null) return '';
    return jsonEncode({
      'subject': i.subjectId,
      'issued': i.issuedOn?.toIso8601String(),
      'until': i.validUntil?.toIso8601String(),
      'reference': i.buyerReference,
      'order': i.purchaseOrder,
      'notes': i.notes,
      'declined': doc.charges.declined,
      'terms': i.terms?.profileId,
      'header': i.header?.toWire(),
      'lines': [
        for (final (at, l) in i.lines.indexed)
          {...l.toDatedWire()}
            ..remove('line_id')
            // the empty line a quote starts with is numbered by the app, not by the person; the charges come after the lines
            ..remove(at < doc.lines.length && doc.lines[at].isUntouched ? 'line_no' : null),
      ],
    });
  }

  /// The form as it stands is what was loaded or saved.
  void markClean(BuildContext context) => _clean = _print(context);

  /// The form holds edits that were never saved.
  bool dirty(BuildContext context) => _print(context) != _clean;

  @override
  void dispose() {
    doc.dispose();
    super.dispose();
  }
}
