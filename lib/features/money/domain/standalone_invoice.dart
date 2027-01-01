// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- a standalone customer invoice as the composer holds it: the
// facts a person enters (a customer, explicit dates and itemised lines) and
// what the server answers (a saved revision, a preview, an issued invoice).
// Nothing here computes an amount or a rate: the server does, and the
// preview is its own answer.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'credit_note_check.dart';
import 'previewed_document.dart';
import 'standalone_line.dart';

export 'credit_note_check.dart';
export 'line_price.dart';
export 'line_unit_codes.dart';
export 'standalone_line.dart';

/// #4712 -- the payment terms a quote or a standalone invoice names: a payment-term profile of the business, or none (the
/// customer's own profile, else the business's default). A draft carries one only while the business keeps profiles.
class DocumentTerms {
  const DocumentTerms(this.profileId);

  /// The profile named; null: the customer's.
  final String? profileId;
}

/// The draft as the composer edits it.
class StandaloneDraft {
  const StandaloneDraft({
    required this.subjectMemberId,
    required this.serviceDate,
    required this.dueOn,
    required this.lines,
    this.draftId,
    this.revision,
    this.buyerReference = '',
    this.purchaseOrder = '',
    this.terms,
    this.paymentMethod = '',
    this.requestId,
  });

  /// The request a new draft is made by: sent again after a lost answer, it makes the draft one time. Null for a save of
  /// a draft that is there.
  final String? requestId;

  /// Null until the first save; with [revision], the saved state this edits.
  final String? draftId;
  final int? revision;

  /// The customer: a member of the business, the financial subject.
  final String subjectMemberId;
  final DateTime serviceDate;
  final DateTime dueOn;
  final String buyerReference;
  final String purchaseOrder;
  final List<StandaloneLine> lines;

  /// The terms the invoice names; null while the business keeps no profiles (nothing is sent).
  final DocumentTerms? terms;

  /// How the order behind the draft will be paid, a word of the server's list; '' for a draft without an order. Never sent:
  /// the server takes it from the order itself.
  final String paymentMethod;

  List<Map<String, Object?>> linesWire() => [for (final l in lines) l.toWire()];

  /// What a save sends of the draft itself: everything but the terms, which are written on the draft saved.
  Map<String, Object?> toWire() => {
    'p_subject': subjectMemberId,
    'p_service_date': serviceDay,
    'p_due_on': dueDay,
    'p_buyer_reference': buyerReference,
    'p_purchase_order': purchaseOrder,
    'p_lines': linesWire(),
  };

  /// What the draft says, as one comparable text.
  String get content => jsonEncode({...toWire(), 'terms': terms?.profileId});

  /// The same draft, made by the request [id].
  StandaloneDraft madeBy(String id) => _copy(requestId: id);

  /// The same entries, to be written on the draft [saved].
  StandaloneDraft on(StandaloneSaved saved) => _copy(draftId: saved.draftId, revision: saved.revision);

  StandaloneDraft _copy({String? draftId, int? revision, String? requestId}) => StandaloneDraft(
    subjectMemberId: subjectMemberId,
    serviceDate: serviceDate,
    dueOn: dueOn,
    lines: lines,
    draftId: draftId,
    revision: revision,
    buyerReference: buyerReference,
    purchaseOrder: purchaseOrder,
    terms: terms,
    paymentMethod: paymentMethod,
    requestId: requestId,
  );

  String get serviceDay => isoDay(serviceDate);
  String get dueDay => isoDay(dueOn);
}

/// A draft the server saved: its identity, its revision and its lines, each
/// with its stable identity.
class StandaloneSaved {
  const StandaloneSaved({
    required this.draftId,
    required this.revision,
    required this.lines,
  });

  factory StandaloneSaved.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'save_standalone_invoice_draft_v1');
    return StandaloneSaved(
      draftId: r.string('draft_id'),
      revision: r.integer('revision'),
      lines: r.objects('lines', StandaloneLine.fromJson),
    );
  }

  final String draftId;
  final int revision;
  final List<StandaloneLine> lines;
}

/// #5004 -- the draft a project's billing made: the saved draft and the terms it starts from.
class StandaloneProjectDraft {
  const StandaloneProjectDraft({
    required this.saved,
    required this.customer,
    required this.day,
    required this.due,
    required this.reference,
    required this.order,
  });

  factory StandaloneProjectDraft.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'project_work_v1.draft');
    return StandaloneProjectDraft(
      saved: StandaloneSaved.fromJson(json),
      customer: r.string('customer'),
      day: r.dateTime('day'),
      due: DateTime.tryParse(r.raw('due')?.toString() ?? ''),
      reference: r.string('reference'),
      order: r.string('order'),
    );
  }

  final StandaloneSaved saved;

  /// The customer's subject id.
  final String customer;
  final DateTime day;
  final DateTime? due;
  final String reference;
  final String order;
}

/// The invoice an issue made.
class StandaloneIssued {
  const StandaloneIssued({
    required this.invoiceId,
    required this.number,
    required this.replayed,
  });

  factory StandaloneIssued.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'issue_standalone_invoice_v1');
    return StandaloneIssued(
      invoiceId: r.string('invoice_id'),
      number: r.string('number'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String invoiceId;

  /// The number the invoice froze; null when the invoice was found by its
  /// receipt, which does not carry it.
  final String? number;

  /// True when the server recognised the request and answered the invoice an
  /// earlier attempt made.
  final bool replayed;
}

/// What a person does to a standalone draft: each call is the server's own
/// decision; a lost answer to [issue] is never retried by the port.
abstract interface class StandaloneInvoiceCommands {
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  });

  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  });

  /// Issues the CONFIRMED revision under [requestId]; the same id never acts twice.
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  });

  /// #4558 -- issues a credit note of the issued invoice [invoiceId] for [lines] (each a line of it and the quantity
  /// credited) under [requestId]; the same id never acts twice. [reason] is a code of [CreditNoteReason] or a person's own
  /// words, [goods] where its goods go (null: back where they came from). Answers the credit note.
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  });

  /// The figures of that credit note before it is issued; nothing is kept.
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  });
}
