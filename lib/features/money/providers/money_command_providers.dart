// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the money commands: each one decision of a write (#1449) over the repositories it writes through.

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../application/book_repartition.dart';
import '../application/declare_vat.dart';
import '../application/record_consumption.dart';
import '../application/record_payment.dart';
import '../application/save_legal_identity.dart';
import '../application/schedule_expense.dart';
import '../application/settle_invoices.dart';
import '../application/submit_expense.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

part 'money_command_providers.g.dart';

/// #1449 — the decision behind Register payment: the sheet says what was
/// chosen, this says which month it belongs to and whether there is
/// enough to send.
@riverpod
Payments payments(Ref ref) =>
    Payments(ref.watch(memberAccountCommandsProvider));

/// #1449 — the decision behind the legal-identity Save: which of the two
/// aggregates is written first, and therefore which one can be left
/// behind alone.
/// #1449 — sharing a cost: the order of the two writes, and whether the
/// shares booked or are waiting on a validation rule.
/// #1449 — regrouping invoices: which may join, and the number the
/// person is told afterwards.
@riverpod
Settlements settlements(Ref ref) => Settlements(
  ref.watch(invoiceActionCommandsProvider),
  ref.watch(invoiceQueriesProvider),
);

/// #2591 — the facade's one reader: a rule (billing) and money (expenses).
@riverpod
Repartitions repartitions(Ref ref) => Repartitions(
  ref.watch(expenseRepositoryProvider),
  ref.watch(billingRulesRepositoryProvider),
);

/// #1449 — what a VAT period declares on the basis the workspace
/// declares on, and whether the platform took it.
@riverpod
VatDeclarations vatDeclarationCommand(Ref ref) => VatDeclarations(
  ref.watch(taxReportingRepositoryProvider),
  ref.watch(invoiceQueriesProvider),
);

/// #1449 — a recurring expense: what may still be ended, and what
/// answering an occurrence at a different amount means.
@riverpod
ExpenseSchedules expenseScheduleCommand(Ref ref) =>
    ExpenseSchedules(ref.watch(expenseRepositoryProvider));

/// #1449 — a consumed service: whether the shelf holds that many, and
/// which month's bill it lands on.
@riverpod
Consumptions consumptions(Ref ref) =>
    Consumptions(ref.watch(memberAccountCommandsProvider));

/// #1449 — an expense, and whether it may be filed as typed.
@riverpod
Expenses expenses(Ref ref) => Expenses(ref.watch(expenseRepositoryProvider));

@riverpod
LegalIdentity legalIdentity(Ref ref) => LegalIdentity(
  ref.watch(reportTemplateRepositoryProvider),
  ref.watch(workspaceRepositoryProvider),
  ref.watch(taxReportingRepositoryProvider),
);
