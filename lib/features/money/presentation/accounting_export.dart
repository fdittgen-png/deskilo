// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/print_or_retry.dart';
import '../domain/accounting_format.dart';
import '../domain/export_reach.dart' show ExportDays;
import 'accounting_export_run.dart';
import 'sent_invoice.dart';

/// THE ACCOUNTING EXPORT (0074, extended by #669).
///
/// Its own file because it is its own concern — and because
/// invoice_actions.dart was at its length budget to the line, which is
/// the gate doing its job rather than an obstacle to route around.
///
/// Everything here is driven by the registry in
/// `domain/accounting_format.dart`, and that indirection earns its keep:
/// the registry is the single place that says what each file CLAIMS
/// about itself, so a new format cannot be added without someone
/// deciding whether it is a regulatory filing, an accountant exchange or
/// a declared subset. Wiring formats up ad hoc is how one eventually
/// ships claiming more than it can support.
///
/// The files go to Downloads: they are destined for someone else's
/// software. [days] holds the month chosen for the French sales report and
/// the days the page narrowed [shown] to: a sale at the till outside them does not count either.
Future<void> exportAccountingFile(
  BuildContext context,
  WidgetRef ref,
  List<Invoice> shown, {
  required String label,
  AccountingFormat? format,
  ExportDays days = (window: null, reportMonth: null),
}) async {
  // an export is a file, not a page: it carries the true customers while the app is being filmed too
  final invoices = await SentInvoice(context, ref).all(shown);
  if (invoices == null || !context.mounted) return;
  // each try is a run of its own: a run keeps what it read, and reads it once
  return printOrRetry(context, 'accounting export',
      () => AccountingExportRun(context, ref, invoices, label: label, asked: format, reportMonth: days.reportMonth, window: days.window).start(),
      refresh: () => AccountingExportRun.refreshSources(ref));
}
