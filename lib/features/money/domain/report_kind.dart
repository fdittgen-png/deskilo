// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #864 — the report kinds, in ONE place.
//
// Before this, a report kind was a bare string repeated across five
// unconnected switches: the editor's chip list, its extras constant, the
// switch that reads its stored bands, the one that folds them back, and
// the ladder that supplies its defaults. Two of those five fall through
// to "then it must be a reminder", so a kind added to only four of them
// did not fail — it silently became reminder level 1.
//
// That is why "every report can export its design" could not be promised
// structurally: there was no set to iterate and nothing to check a new
// member against. This file is that set. Everything that needs to know
// what report kinds exist, or where one keeps its design, asks here.
import 'package:deskilo_document_model/paper.dart';
import 'package:meta/meta.dart';
import 'invoice_pdf_template.dart';

/// Where a kind's three bands live inside the saved template.
///
/// The document ids and the JSON keys are NOT the same namespace, and
/// pretending otherwise is what the old switches were doing by hand:
/// `invoice` is the template's own header/body/footer, `proforma` and
/// `statement` are named keys, six ids sit under `docs`, and a reminder
/// is an INDEX into an array.
sealed class ReportSlot {
  const ReportSlot();
}

/// The template's own header/body/footer — the invoice itself.
class ReportRootSlot extends ReportSlot {
  const ReportRootSlot();
}

class ReportProformaSlot extends ReportSlot {
  const ReportProformaSlot();
}

class ReportStatementSlot extends ReportSlot {
  const ReportStatementSlot();
}

/// A named key under `docs`.
class ReportDocSlot extends ReportSlot {
  const ReportDocSlot(this.key);
  final String key;
}

/// A 1-based level in the `reminders` array.
class ReportReminderSlot extends ReportSlot {
  const ReportReminderSlot(this.level);
  final int level;
}

/// #4418 -- which document a [ReportKind] is, decoded once from its id, so
/// a screen switches on the document and the compiler checks the switch.
/// The ids are the ones [fixedReportKinds] registers.
enum ReportDocument {
  invoice('invoice'),
  proforma('proforma'),
  statement('statement'),
  agreement('agreement'),
  payments('payments'),
  usage('usage'),
  workspace('workspace'),
  biAnalytics('bi_analytics'),
  workspaceConfiguration('workspace_configuration'),
  status('status'),
  vat('vat'),
  vatDeclaration('vat_declaration'),
  coa('coa'),
  generalLedger('general_ledger'),
  trialBalance('trial_balance'),
  journals('journals'),
  bankReconciliation('bank_reconciliation'),
  purchaseOrder('purchase_order'),
  quote('quote'),
  order('order'),
  deliveryNote('delivery_note'),
  customerStatement('customer_statement'),
  customerStatementPeriod('customer_statement_period'),
  stockExpiry('stock_expiry'),
  badges('badges'),
  spaceCodes('space_codes'),
  tillReceipt('till_receipt'),
  tillDayReport('till_day_report'),

  /// A dunning reminder, at any level (`r1`, `r2`, ...).
  reminder(''),

  /// An id this app does not register (a design from a newer app, or a
  /// typo): edited and printed by its bands, with its id for a name.
  unknown('');

  const ReportDocument(this.id);

  /// The id a [ReportKind] of this document carries.
  final String id;

  /// The document [id] names; [unknown] when none does. A reminder level is
  /// read by [ReportKind.document], which knows the slot.
  static ReportDocument fromId(String? id) {
    for (final d in values) {
      if (d.id.isNotEmpty && d.id == id) return d;
    }
    return unknown;
  }

  /// The two documents of an invoice itself: the invoice and its proforma.
  bool get isInvoiceDocument => this == invoice || this == proforma;
}

/// One report the designer can edit and the exchange format can carry.
class ReportKind {
  const ReportKind({required this.id, required this.slot,
      this.numbersFirstPage = false, this.papers = Paper.sheets, this.takesLayout = true});

  /// The id used in the editor, the export file and every widget key.
  final String id;
  final ReportSlot slot;

  /// #2862 — a report read as a whole ("Page 1/5" on every page) rather
  /// than a letter, whose number starts on page 2.
  final bool numbersFirstPage;

  /// #3852 — the papers this report is printed on. A report on another
  /// paper is never scaled to it.
  final List<Paper> papers;

  /// Whether a positioned layout can print this report. One that cannot is always printed from its bands.
  final bool takesLayout;

  /// #3852 — the paper this kind is printed on for a business whose
  /// documents are printed on [business]: that paper when the kind declares
  /// it, else null, its design's own.
  Paper? printedOn(Paper? business) => business != null && papers.contains(business) ? business : null;

  /// The ids of the reports whose design may print this one, its own before the other: a proforma without a design of its
  /// own takes the invoice's.
  List<String> get designedBy => [id, if (slot is ReportProformaSlot) 'invoice'];

  bool get isReminder => slot is ReportReminderSlot;

  /// [id] decoded.
  ReportDocument get document =>
      isReminder ? ReportDocument.reminder : ReportDocument.fromId(id);
}

/// The kinds that exist regardless of configuration, in the order the
/// editor shows them.
@visibleForTesting
const List<ReportKind> fixedReportKinds = [
  ReportKind(id: 'invoice', slot: ReportRootSlot()),
  ReportKind(id: 'proforma', slot: ReportProformaSlot()),
  ReportKind(id: 'statement', slot: ReportStatementSlot()),
  // #494 — the further documents.
  ReportKind(id: 'agreement', slot: ReportDocSlot('agreement')),
  ReportKind(id: 'payments', slot: ReportDocSlot('payments')),
  // #873 — the month's consumption against what was paid ahead.
  ReportKind(id: 'usage', slot: ReportDocSlot('usage')),
  ReportKind(id: 'workspace', slot: ReportDocSlot('workspace')),
  ReportKind(id: 'bi_analytics', slot: ReportDocSlot('bi_analytics')),
  ReportKind(id: 'workspace_configuration', slot: ReportDocSlot('workspace_configuration'),
      numbersFirstPage: true),
  // #934 — the treasurer's view over a range of months.
  ReportKind(id: 'status', slot: ReportDocSlot('status')),
  // #878 — the period's VAT positions, for the accountant.
  ReportKind(id: 'vat', slot: ReportDocSlot('vat')),
  ReportKind(id: 'vat_declaration', slot: ReportDocSlot('vat_declaration')),
  // #822 — the three structural documents.
  ReportKind(id: 'coa', slot: ReportDocSlot('coa')),
  // #2376 — the books as an accountant reads them, from the FEC's postings.
  ReportKind(id: 'general_ledger', slot: ReportDocSlot('general_ledger'),
      numbersFirstPage: true),
  ReportKind(id: 'trial_balance', slot: ReportDocSlot('trial_balance'),
      numbersFirstPage: true),
  ReportKind(id: 'journals', slot: ReportDocSlot('journals'),
      numbersFirstPage: true),
  ReportKind(id: 'bank_reconciliation', slot: ReportDocSlot('bank_reconciliation'),
      numbersFirstPage: true),
  // #3307 — the order the space sends its supplier.
  ReportKind(id: 'purchase_order', slot: ReportDocSlot('purchase_order')),
  // #4166 — what a business sends a customer before invoicing: a quote.
  ReportKind(id: 'quote', slot: ReportDocSlot('quote')),
  // #4623 — the order confirmation a business sends its customer.
  ReportKind(id: 'order', slot: ReportDocSlot('order')),
  // #4561 — the note that goes with goods delivered apart from their invoice.
  ReportKind(id: 'delivery_note', slot: ReportDocSlot('delivery_note')),
  // #3673 — a customer's open items as of a date, one currency each.
  ReportKind(id: 'customer_statement', slot: ReportDocSlot('customer_statement')),
  // #3839 — a customer's statement for a period, one currency each.
  ReportKind(id: 'customer_statement_period', slot: ReportDocSlot('customer_statement_period')),
  // #4431 — the stock's expiry report, from the stock page.
  ReportKind(id: 'stock_expiry', slot: ReportDocSlot('stock_expiry')),
  // The two cover sheets go before pages of codes and are drawn from their bands alone.
  ReportKind(id: 'badges', slot: ReportDocSlot('badges'), takesLayout: false),
  ReportKind(id: 'space_codes', slot: ReportDocSlot('space_codes'), takesLayout: false),
  // #4481 — the till's receipt and its day report, on a roll; #4367 — the day report also on A4, for the books.
  ReportKind(id: 'till_receipt', slot: ReportDocSlot('till_receipt'), papers: Paper.rolls),
  ReportKind(id: 'till_day_report', slot: ReportDocSlot('till_day_report'), papers: [...Paper.rolls, Paper.a4]),
];

/// The most reminder levels any lookup by id needs to consider: the
/// dunning rules never configure more, so an `rN` beyond it is a typo,
/// not a level. (#1154 — was the literal 9 in two places.)
const int kMaxReminderLevels = 9;

/// Every kind, including the reminder levels the dunning rules configure.
/// [reminderLevels] is 0 when dunning is off, and the reminders simply
/// do not exist then — not "exist but are hidden".
List<ReportKind> reportKinds({int reminderLevels = 0}) => [
      ...fixedReportKinds,
      for (var level = 1; level <= reminderLevels; level++)
        ReportKind(id: 'r$level', slot: ReportReminderSlot(level)),
    ];

/// The kind [id] names, or null when nothing does.
///
/// Null is the point: the old code parsed an unknown id as a reminder
/// level and carried on, so a typo edited level 1 instead of failing.
ReportKind? reportKindById(String id, {int reminderLevels = 0}) {
  for (final kind in reportKinds(reminderLevels: reminderLevels)) {
    if (kind.id == id) return kind;
  }
  return null;
}

/// The bands [template] stores for [kind], empty when it has none.
ReportBands bandsOf(InvoicePdfTemplate template, ReportKind kind) =>
    switch (kind.slot) {
      ReportRootSlot() => template.invoiceBands,
      ReportProformaSlot() => template.proforma,
      ReportStatementSlot() => template.statement,
      ReportDocSlot(:final key) =>
        template.extraDocs[key] ?? ReportBands.empty,
      ReportReminderSlot(:final level) =>
        template.reminderBands(level) ?? ReportBands.empty,
    };

/// [template] with [kind]'s positioned layout replaced; an empty
/// [xml] removes it, and the kind falls back to its bands.
InvoicePdfTemplate withLayout(
  InvoicePdfTemplate template,
  ReportKind kind,
  String xml,
) {
  final next = Map<String, String>.of(template.layouts);
  if (xml.trim().isEmpty) {
    next.remove(kind.id);
  } else {
    next[kind.id] = xml;
  }
  return template.copyWith(layouts: next);
}

/// [template] with [kind]'s bands replaced.
InvoicePdfTemplate withBands(
  InvoicePdfTemplate template,
  ReportKind kind,
  ReportBands bands,
) =>
    switch (kind.slot) {
      ReportRootSlot() => template.copyWith(invoice: bands),
      ReportProformaSlot() => template.copyWith(proforma: bands),
      ReportStatementSlot() => template.copyWith(statement: bands),
      ReportDocSlot(:final key) => template.withDoc(key, bands),
      ReportReminderSlot(:final level) => template.withReminder(level, bands),
    };
