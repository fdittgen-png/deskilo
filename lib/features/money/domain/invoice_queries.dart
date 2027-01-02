// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'billing_rules.dart';
import 'command_receipt.dart';
import 'invoice_steps.dart';
import 'reminder_evidence.dart';

/// When a payment was received: the calendar day it states ([occurredOn], no
/// instant, so no zone moves it), else the instant it was booked.
typedef ReceiptDay = ({DateTime? occurredOn, DateTime createdAt});

/// What one person would be invoiced for a month: the lines and their total.
typedef InvoicePreview = ({List<InvoiceLine> lines, int totalCents});

/// The bills of a month for the people asked together: [bills] by member id, of whoever has something in the month, and
/// [failed], the people whose bill could not be computed or read. Whoever is in neither has nothing in the month.
///
/// [left] names who left and may still be invoiced for the month, whoever was asked for: a list of the members of today
/// does not hold them. A server from before names nobody.
typedef MonthPreviews = ({Map<String, InvoicePreview> bills, Set<String> failed, List<LeftMonth> left});

/// The month of somebody who left and may still be invoiced for it: the [name] an invoice of theirs carries, their last
/// day ([until], null when it is not known), the part that may be invoiced ([kind], the use alone where the fee may
/// not), and the [bill], null when it could not be computed or read.
typedef LeftMonth = ({String memberId, String name, DateTime? until, InvoiceKind kind, InvoicePreview? bill});

/// How many people one [InvoiceQueries.previewMonth] asks for: enough for a small business in one request, few enough
/// that the request of a large one ends within the server's time limit.
const monthPreviewBatch = 50;

/// #2591 C1 — the read side of the invoice archive and the invoice
/// lifecycle: the register, the preview, the readiness check, the matches,
/// the instalments, the reminders. Nothing here writes, so a consumer that
/// only reads invoices needs no other member of the money boundary.
abstract interface class InvoiceQueries {
  /// The invoice archive (0060): the member's own invoices — admins see
  /// everyone's (RLS decides).
  Future<List<Invoice>> fetchInvoices(String workspaceId);

  /// The invoice [invoiceId] of [workspaceId]; null when there is none the reader may read (RLS decides, as for the
  /// archive).
  Future<Invoice?> fetchInvoice(String workspaceId, String invoiceId);

  /// #2585 C2 — the receipt of the attempt named [requestId] (RPC
  /// `financial_command_outcome_v1`): only the caller's own attempt in
  /// [workspaceId] can be found. Reads, never writes.
  Future<CommandReceipt> invoiceCommandOutcome({
    required String workspaceId,
    required String requestId,
  });

  /// Every part a match settled, as `(payment ledger id, cents)` pairs, one
  /// per junction row (#506, #3671): the candidates list offers only what is
  /// left of a payment.
  Future<List<(String, int)>> fetchConsumedPaymentIds(String workspaceId);

  /// The account credits kept by a match that still waits for its approval:
  /// each is on the account and pays nothing until then. The match's request
  /// says whether it waits; for a person who may not read that request its
  /// credit is not named here and counts as free. The server then refuses its
  /// use (DKI12), which the app says in a sentence.
  Future<Set<String>> fetchWaitingCreditIds(String workspaceId);

  /// The day the money of account credit [creditLedgerId] was received: of
  /// the payment whose match made it, followed back through any credit in
  /// between. Null when no match made the credit.
  Future<ReceiptDay?> creditReceiptDay({
    required String workspaceId,
    required String creditLedgerId,
  });

  /// What [createInvoice] would issue for [period], without issuing
  /// (RPC `preview_invoice`, 0062).
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  });

  /// The same as [previewInvoice] for several people in one request, at most [monthPreviewBatch] of them (RPC
  /// `preview_invoices_v1`). Only for whoever may see the bills of others.
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  });

  /// What stops [createInvoice] from issuing for [period] (RPC
  /// `invoice_issue_readiness`, 0365): the essential details of a legal
  /// invoice that are still missing, as stable keys; empty when nothing
  /// is. A dry run of the very same issue, so the two cannot disagree.
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  });

  /// invoiceId → reminder count + last reminder instant (0066).
  /// #1922 (0334) — the reminders of one invoice and what is known about
  /// their delivery (RPC `invoice_reminder_evidence`): issuers and the
  /// invoice's own member only.
  Future<List<ReminderEvidence>> fetchReminderEvidence(String invoiceId);

  Future<Map<String, ({int count, DateTime last})>> fetchInvoiceReminders(
    String workspaceId,
  );

  /// What happened to the invoices of the member [customerId], with its day: every payment that counts and every
  /// reminder, one by one.
  Future<InvoiceSteps> fetchInvoiceSteps({required String workspaceId, required String customerId});

  /// invoiceId → its match (0067). status 'pending' while a validation
  /// quorum decides; a reject deletes the row (the invoice reopens).
  Future<Map<String, InvoiceMatch>> fetchInvoiceMatches(String workspaceId);

  /// The parts in which each credit note was paid back or kept as credit, by
  /// credit note, the first day first; the waiting ones are among them.
  Future<Map<String, List<CreditNoteRefund>>> fetchCreditNoteRefunds(String workspaceId);

  /// #2355 — invoiceId → every payment matched to it, one by one
  /// (`invoice_match_payments`, 0101): an invoice paid in instalments
  /// falls into as many VAT periods as it had payments on a receipts
  /// basis. Empty for an invoice whose match records no junction row.
  Future<Map<String, List<TaxPointPayment>>> fetchInvoiceInstalments(
    String workspaceId,
  );
}
