// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/bill_sections.dart';
import '../../domain/report_data.dart';
import '../../domain/report_data_bill.dart';
import '../../domain/report_data_letters.dart';
import '../../domain/report_facts.dart' show StatementFacts;
import '../../domain/report_kind.dart';
import '../../providers/money_providers.dart';
import '../bill_words.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import '../report_facts_of.dart';
import '../report_strings_l10n.dart';

/// #1061 — the live data for the designer's SELECTED document, or null
/// when the app has none yet (→ simulated sample data). Moved out of
/// the template sheet: the sheet designs, this decides what a design is
/// previewed against.
Map<String, Object?>? liveReportData(
    BuildContext context, WidgetRef ref, String doc) {
  // #3680 — the live data is drawn only from reads that answered: one still
  // running or failed leaves the preview on the sample, never on a document
  // built from an empty list.
  try {
    return _liveReportData(context, ref, doc);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('reports', 'live preview data not answered',
        error: e, stackTrace: st);
    return null;
  }
}

Map<String, Object?>? _liveReportData(
    BuildContext context, WidgetRef ref, String doc) {
  // No reference yet: no live data, the preview falls back to the sample.
  final reference = workspaceTaxReference(ref);
  if (reference == null) return null;
  final invoices = ref.read(invoicesProvider).requireValue;
  final liveWorkspace = ref.read(currentWorkspaceProvider).value;
  switch (ReportDocument.fromId(doc)) {
    case ReportDocument.invoice:
      if (invoices.isEmpty) return null;
      return {...invoiceReportData(reportStringsFor(context), invoices.first,
          proforma: false, copy: false, workspace: liveWorkspace, reference: reference), ...invoicePrintPeopleOf(ref, invoices.first).data};
    case ReportDocument.proforma:
      if (invoices.isEmpty) return null;
      return {...invoiceReportData(reportStringsFor(context), invoices.first,
          proforma: true, copy: false, workspace: liveWorkspace, reference: reference), ...invoicePrintPeopleOf(ref, invoices.first).data};
    case ReportDocument.statement:
      final now = ref.read(clockProvider).now();
      final period =
          yearMonth(now.year, now.month);
      final statement =
          ref.read(myStatementProvider(period)).value;
      final workspace = ref.read(currentWorkspaceProvider).value;
      final me = ref.read(myMemberProvider).value;
      final names = ref.read(memberNamesProvider).requireValue;
      if (statement == null || workspace == null) return null;
      // the bill's own lists, as its export prints them
      final ledger = ref.read(myLedgerProvider).value;
      final events = ref.read(eventsProvider).value;
      return statementReportData(
        reportStringsFor(context),
        StatementFacts(
          statement: statement,
          workspaceName: workspace.name,
          memberName: names[me?.id] ?? '',
          periodLabel: statement.period,
          currencyCode: workspace.currencyCode,
          workspace: workspace,
          memberTerms: me == null ? null : memberTermsFor(ref, me.id),
          printedAt: now,
        ),
        reference: reference,
        bill: me == null || ledger == null || events == null
            ? null
            : BillFacts(
                sections: buildBillSections(
                  period: period, memberId: me.id, ledger: ledger, pendingEvents: events, nowPeriod: period,
                ),
                words: billWordsOf(context.l10n, statement),
                timezone: workspace.timezone,
              ),
      );
    case ReportDocument.agreement:
      final me = ref.read(myMemberProvider).value;
      final names = ref.read(memberNamesProvider).requireValue;
      if (me == null) return null;
      return agreementReportData(
          reportStringsFor(context), agreementFactsOf(ref),
          memberName: names[me.id] ?? '',
          subscriptionPct: me.subscriptionPct, reference: reference,
          memberTerms: memberTermsFor(ref, me.id));
    case ReportDocument.payments:
      final me = ref.read(myMemberProvider).value;
      final names = ref.read(memberNamesProvider).requireValue;
      final now = ref.read(clockProvider).now();
      final period =
          yearMonth(now.year, now.month);
      if (me == null) return null;
      return paymentsReportData(
          reportStringsFor(context), paymentsFactsOf(ref, period),
          period: period, memberName: names[me.id] ?? '', reference: reference,
          memberTerms: memberTermsFor(ref, me.id));
    case ReportDocument.workspace:
      return workspaceReportData(reportStringsFor(context),
          workspaceFactsOf(ref, context.l10n), reference: reference);
    case ReportDocument.status:
      return null; // #934 — sample data; the live view prints from its screen.
    default:
      if (!_previewsReminder(doc, invoices)) return null;
      return reminderReportData(
          reportStringsFor(context), reminderFactsOf(ref, invoices.first),
          invoices.first, level: int.tryParse(doc.substring(1)) ?? 1, reference: reference);
  }
}

/// Only a reminder level previews against an invoice; every other kind
/// (the CoA, the badge and code sheets, #2376 the book reports printed
/// from the accounting export) previews the sample data.
bool _previewsReminder(String doc, List<Object?> invoices) =>
    invoices.isNotEmpty &&
    reportKindById(doc, reminderLevels: kMaxReminderLevels)?.slot
        is ReportReminderSlot;
