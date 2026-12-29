// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What belongs to a project beside its work: its orders and their invoices, the invoices of its work, their credit notes,
// its purchase orders and the bills. The server lists them; nothing here is added up.

/// What a document of a project is.
enum ProjectDocumentKind {
  order('order'),
  invoice('invoice'),
  creditNote('credit_note'),
  purchaseOrder('purchase_order'),
  bill('bill'),

  /// A kind a newer server names and this app does not know: it is said by the server's word and opens nothing.
  unknown('');

  const ProjectDocumentKind(this.wire);

  /// The server's word.
  final String wire;

  /// The kind the server calls [wire].
  static ProjectDocumentKind of(String wire) =>
      values.firstWhere((k) => k != unknown && k.wire == wire, orElse: () => unknown);
}

/// Where an invoice or a credit note of a project stands.
enum ProjectInvoiceState {
  voided('void'),
  credited('credited'),
  paid('paid'),
  partlyPaid('partly'),
  unpaid('unpaid'),

  /// A part was paid and the rest was given up: it was never paid whole, and nothing is asked for it any more.
  givenUp('given_up'),

  /// A state a newer server names and this app does not know: it is said by the server's word.
  unknown('');

  const ProjectInvoiceState(this.wire);

  /// The server's word.
  final String wire;

  /// The state the server calls [wire].
  static ProjectInvoiceState of(String wire) =>
      values.firstWhere((s) => s != unknown && s.wire == wire, orElse: () => unknown);
}

/// One document of a project, as the server lists it. What it does not have is null.
class ProjectDocument {
  const ProjectDocument({
    required this.kind,
    required this.kindWire,
    required this.id,
    required this.day,
    required this.currency,
    this.number,
    this.netMinor,
    this.state,
  });

  final ProjectDocumentKind kind;

  /// The kind in the server's word.
  final String kindWire;
  final String id;

  /// Its day in the business, `yyyy-mm-dd`.
  final String day;

  /// The currency it was written in, which need not be the business's.
  final String currency;

  /// Its number; null for a supplier's bill that names none.
  final String? number;

  /// Its amount before VAT in the smallest unit of [currency]; null while nobody knows it, as of an order that is not
  /// confirmed.
  final int? netMinor;

  /// Where it stands, in the word the server keeps for its kind; null for a credit note that counts.
  final String? state;
}

/// The documents of a project, the newest first.
class ProjectDocuments {
  const ProjectDocuments({required this.listed, this.rest = 0});

  /// Nothing to show: also for a person who may not see them, and on a server that does not know them.
  static const none = ProjectDocuments(listed: []);

  final List<ProjectDocument> listed;

  /// How many older ones the server left out of the list.
  final int rest;

  /// How many there are.
  int get count => listed.length + rest;
}
