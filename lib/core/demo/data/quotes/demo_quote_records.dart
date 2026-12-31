// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what the Demo keeps of a customer quote: the quote with its decision and conversion, and each revision
// with its lines, its version and, once sent, the frozen invoice lines and their total.
import 'demo_quotes_domain.dart';

/// One quote of a space.
class DemoQuote {
  DemoQuote(this.id, this.subjectId);

  final String id;

  /// The customer it is for; a draft changes hands when two records are joined.
  String subjectId;
  String? reference;
  QuoteStatus status = QuoteStatus.draft;
  final List<DemoQuoteRevision> revisions = [];
  QuoteDecision? decision;

  /// When and why it was set aside, once it was.
  QuoteSetAside? setAside;
  String? invoiceId;
  String? invoiceNumber;

  /// The draft a conversion prepared, and the digest of what differs.
  String? conversionDraftId;
  int? conversionRevision;
  String? conversionDigest;

  /// The revision sent last and not replaced since, if any.
  DemoQuoteRevision? get current =>
      revisions.where((r) => r.sent && !r.superseded).lastOrNull;
}

/// One revision of a quote.
class DemoQuoteRevision {
  DemoQuoteRevision(
    this.revision,
    this.issuedOn,
    this.validUntil,
    List<StandaloneLine> lines, {
    this.notes = '',
  }) : lines = [...lines];

  final int revision;
  DateTime issuedOn;
  DateTime validUntil;
  List<StandaloneLine> lines;

  /// The identities of the lines whose variant was still to be chosen when the draft was last saved.
  Set<String> variantsOpen = const {};
  String notes;
  String buyerReference = '';
  String purchaseOrder = '';
  String?
  termsProfileId; // #4712: the profile the revision names; null: the customer's
  int version = 1;

  /// The revision's header store: the day the customer wants the goods by.
  QuoteHeader header = const QuoteHeader();
  bool sent = false;
  bool superseded = false;
  int totalCents = 0;

  /// The invoice line snapshots of a sent revision.
  List<Map<String, Object?>> frozen = const [];
}
