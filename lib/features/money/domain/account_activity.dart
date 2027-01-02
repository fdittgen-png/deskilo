// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/backend/operation_context.dart' show WorkspaceTarget;
import 'finance_overview.dart';

/// Account RPC projection. It contains neither operator stamps nor other
/// members' data. Currency belongs to each record; pages are never summed.
enum AccountActivityKind { invoices, payments, usage }

typedef ActivityCursor = ({DateTime at, String id});

/// The rows `my_financial_activity` answers per page (its `limit 50`): a
/// shorter page is the last one. Not a choice; the RPC fixes it.
const int activityPageSize = 50;

/// Every row [page] answers, page after page by the keyset cursor, until a
/// page is shorter than [activityPageSize] (or the cursor stops moving, so
/// a host that repeats its last page cannot hold the reader forever). A
/// failed page fails the whole read: an export is never silently short.
Future<List<AccountActivity>> everyActivityPage(
  Future<List<AccountActivity>> Function(ActivityCursor? before) page,
) async {
  final all = <AccountActivity>[];
  ActivityCursor? before;
  while (true) {
    final rows = await page(before);
    // The same page again: nothing new is coming.
    if (before != null && rows.isNotEmpty && rows.last.cursor == before) {
      return all;
    }
    all.addAll(rows);
    if (rows.length < activityPageSize) return all;
    before = rows.last.cursor;
  }
}

/// #4418 -- where one row of `my_financial_activity` stands, decoded once
/// from its `status` text: a payment's (created, failed, reversed,
/// confirmed, awaiting a match), an invoice's (issued, voided, regrouped)
/// or a usage's (corrected).
enum ActivityStatus {
  created('created'),
  failed('failed'),
  reversed('reversed'),
  confirmed('confirmed'),
  awaitingMatch('awaiting_match'),
  voided('voided'),
  regrouped('regrouped'),
  issued('issued'),
  corrected('corrected'),

  /// A status a newer server sent and this app does not know (#3730): the
  /// row is shown without a status word.
  unknown('');

  const ActivityStatus(this.wire);

  /// The name the server sends.
  final String wire;

  /// [raw] as this app reads it; a value it does not know is [unknown].
  static ActivityStatus fromWire(String? raw) {
    for (final s in values) {
      if (s != unknown && s.wire == raw) return s;
    }
    return unknown;
  }
}

class AccountActivity {
  const AccountActivity({
    required this.id,
    required this.workspaceId,
    required this.workspaceName,
    required this.occurredAt,
    required this.reference,
    required this.description,
    required this.currency,
    required this.status,
    this.installationId,
    this.amountCents,
    this.minutes,
    this.financialSubjectId,
    this.creditsInvoice = false,
    this.stillDueCents,
    this.paidInFull = false,
  });
  final String id,
      workspaceId,
      workspaceName,
      reference,
      description,
      currency,
      status;
  /// Identity supplied by the verified reader of this page.
  final String? installationId;
  WorkspaceTarget? get target => installationId == null ? null
      : WorkspaceTarget.local(installationId: installationId!, workspaceId: workspaceId);
  String get networkId => target?.networkId ?? workspaceId;

  AccountActivity onInstallation(String installationId) => AccountActivity(
    installationId: installationId,
    id: id,
    workspaceId: workspaceId,
    workspaceName: workspaceName,
    occurredAt: occurredAt,
    reference: reference,
    description: description,
    currency: currency,
    status: status,
    amountCents: amountCents,
    minutes: minutes,
    financialSubjectId: financialSubjectId,
    creditsInvoice: creditsInvoice,
    stillDueCents: stillDueCents,
    paidInFull: paidInFull,
  );

  /// #4164 B2 (0911) — the financial subject the row belongs to (the
  /// seller-local `members.id`); null from a host that does not name it.
  final String? financialSubjectId;

  /// Whether the document names an invoice it credits (1419); false for a
  /// payment, for a usage and from a host that does not answer it.
  final bool creditsInvoice;

  /// What is left to pay of an invoice, a payment that waits for its approval not counted; null for anything else and
  /// from a server that does not say it.
  final int? stillDueCents;

  /// Whether payments brought an invoice to its end: false too where credit notes or the business took the rest off.
  final bool paidInFull;

  final DateTime occurredAt;
  final int? amountCents, minutes;

  /// Whether the row is a credit note, by the one rule the documents follow.
  /// Only a document can be one: a payment that was reversed is none.
  bool get isCreditNote => switch (state) {
    ActivityStatus.issued || ActivityStatus.voided || ActivityStatus.regrouped =>
      isCreditNoteTotal(amountCents ?? 0, creditsInvoice: creditsInvoice),
    _ => false,
  };

  /// [status] decoded.
  ActivityStatus get state => ActivityStatus.fromWire(status);
  ActivityCursor get cursor => (at: occurredAt, id: id);

  /// #2387 — read through [JsonReader]; the context names the RPC.
  factory AccountActivity.fromJson(Map<String, dynamic> row) {
    final r = JsonReader(row, context: 'my_financial_activity');
    return AccountActivity(
      id: r.string('id'),
      workspaceId: r.string('workspace_id'),
      workspaceName: r.string('workspace_name'),
      occurredAt: r.dateTime('occurred_at'),
      reference: r.stringOr('reference'),
      description: r.stringOr('description'),
      currency: r.string('currency'),
      status: r.string('status'),
      amountCents: r.intOrNull('amount_cents'),
      minutes: r.intOrNull('minutes'),
      financialSubjectId: r.stringOrNull('financial_subject_id'),
      creditsInvoice: r.boolOr('credits_invoice', fallback: false),
      stillDueCents: r.intOrNull('still_due_cents'),
      paidInFull: r.boolOr('paid_in_full', fallback: false),
    );
  }
}

abstract interface class AccountActivityRepository {
  /// Me › Finances: my invoices (outstanding and paid) and reminders across
  /// every workspace I belong to (0380).
  Future<FinanceOverview> overview();

  Future<List<AccountActivity>> list(
    AccountActivityKind kind, {
    ActivityCursor? before,
  });
}
