// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The state of the order editor: the working draft as it is typed, and what the last save or confirmation answered.
import 'package:flutter/material.dart';
import '../../../../core/backend/open_requests.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/customer_order.dart';
import '../../domain/delivery_term.dart';
import '../standalone/document_composer.dart';
import '../standalone/line_asks.dart';
import '../standalone/line_pricing.dart';
import '../standalone/numbered_lines.dart';
import 'order_one_time_customer.dart';
import 'order_project_proposal.dart';

/// What the editor holds: the fields of the working draft, the order and draft
/// version it edits (null until the first save of a new order) and where the
/// save stands. A change tells its listeners; the screen rebuilds from it.
class OrderEditorForm extends ChangeNotifier {
  OrderEditorForm(this.orderId) {
    // a VAT number is chosen among those of one customer
    doc.onOtherCustomer = () {
      if (header.handover.chosenVatId != null) header = header.withHandover(header.handover.withVatId(null));
    };
  }

  final doc = CommercialDocumentDraft();
  String? orderId;

  /// The save that makes a new order, asked for again by its request while its answer is missing.
  final firstSave = FirstSave<OrderDraftInput, OrderSaved>((input) => input.content);
  int? version;
  int? revision;

  /// The draft's header store, as read and as its fields changed it; saved whole, so no key it held is lost. It
  /// carries the order's kind too, which the server keeps on the order.
  CustomerOrderHeader get header => _header;
  CustomerOrderHeader _header = const CustomerOrderHeader();
  set header(CustomerOrderHeader header) {
    // the order's own word on its charges changed: what a refusal said of it holds no longer
    if (header.policies.deliveryCharges != _header.policies.deliveryCharges) doc.charges.refusedBy = null;
    // another term is entered: what stopped the last save holds no longer
    if (header.handover.term != _header.handover.term) doc.termRefused = null;
    // a return asks for no term, so one half typed before would stop its save without a field to say so
    final halfTyped = header.type == OrderType.returnOrder && header.handover.term?.refused == DeliveryTerm.placeFact;
    _header = halfTyped ? header.withHandover(header.handover.withTerm(null)) : header;
  }

  /// Whether the order's kind is fixed: it is once the order was confirmed.
  bool typeFixed = false;

  /// The project proposed for the customer of a new order, until the person decides.
  final proposal = OrderProjectProposal();

  /// The title of the project the draft was saved for, which names it while the project book is not read.
  String? savedProjectTitle;

  /// A customer met once, entered on the order in place of one chosen from the list.
  final oneTime = OrderOneTimeCustomer();

  /// The quote line each line came from, by the line's identity, as the server last answered; the server keeps them
  /// on every save, so the editor only shows them.
  Map<String, OrderLineOrigin> origins = const {};

  /// The days of each line by its identity, as the server last answered: the editor shows the ship day beside the line.
  Map<String, OrderLineDates> dates = const {};

  /// What was said about the home VAT of the order's goods, as the server last answered.
  List<GoodsHomeVatSaid> goodsSaid = const [];
  bool loaded = false;
  bool busy = false;
  String? said;

  void changed() => notifyListeners();

  /// Takes the working draft of [order] into the form (once), without telling anyone: it runs while the screen builds. An
  /// order without a draft leaves the form waiting for one (#5837).
  void load(CustomerOrder order, {String locale = 'en'}) {
    final draft = order.draft;
    if (draft == null) return;
    loaded = true;
    // what was saved stands, also an order saved for no project
    proposal.decided();
    savedProjectTitle = order.projectTitle;
    doc
      ..subject = order.subjectId
      ..startDate = draft.orderedOn
      ..endDate = draft.requestedOn
      ..termsProfileId = draft.paymentTermProfileId;
    header = order.draftHeader;
    typeFixed = order.typeFixed;
    doc.reference.text = draft.buyerReference;
    doc.notes.text = draft.notes;
    version = draft.draftVersion;
    revision = draft.revision;
    origins = draft.lineOrigins;
    dates = draft.lineDates;
    goodsSaid = draft.goodsAbroad?.said ?? const [];
    doc.replaceLines(draft.lines, locale: locale);
    doc.charges.declined = header.chargesDeclined;
    acceptPrices(doc.lines, draft.acceptedLines, discount: header.discountPercent);
    // #4996 -- the lines read in the order of their numbers; a line without one is numbered
    if (doc.numberStep case final step?) doc.startNumbering(step);
    doc.takeMissing(draft.missing, draft.lines);
  }

  /// The draft as the server takes it, or null before a customer is chosen or while the one-time customer entered
  /// breaks a rule of the customer form (its problems are then shown under its fields); [namesTerms] while the
  /// business keeps payment-term profiles (#4712).
  OrderDraftInput? input(BuildContext context, {required bool namesTerms}) {
    final subject = doc.subject;
    // an invented customer is not sent: the order keeps the one it names
    final entered = oneTime.sends;
    final party = entered ? oneTime.check(context.l10n) : null;
    if (entered && party == null) return null;
    if (subject == null && party == null) return null;
    // the order's day replaces its lines' days, as the server stores them: cleared later, the lines keep it
    doc.giveLinesDay(doc.endDate);
    return OrderDraftInput(
      subjectId: subject,
      oneTimeParty: party,
      orderedOn: doc.startDate,
      requestedOn: doc.endDate,
      buyerReference: doc.referenceText,
      notes: doc.notesText,
      lines: doc.toLines(context),
      terms: namesTerms ? DocumentTerms(doc.termsProfileId) : null,
      header: switch (doc.charges.declined) {
        final codes? => header.withChargesDeclined(codes),
        null => header,
      },
    );
  }

  @override
  void dispose() {
    doc.dispose();
    oneTime.dispose();
    super.dispose();
  }
}
