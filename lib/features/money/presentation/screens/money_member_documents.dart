// SPDX-License-Identifier: AGPL-3.0-or-later




import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/print_or_retry.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/bill_sections.dart';
import '../../domain/invoice_balance.dart';
import '../../domain/report_data_bill.dart';
import '../../domain/report_data_letters.dart';
import '../../domain/report_facts.dart';
import '../../domain/report_kind.dart';
import '../../domain/statement.dart';
import '../../providers/money_providers.dart';
import '../../providers/usage_providers.dart';
import '../../providers/usage_read_providers.dart';
import '../bill_words.dart';
import '../invoice_actions.dart' show requireWorkspaceTaxReference;
import '../invoice_documents.dart';
import '../report_actions.dart';
import '../report_facts_of.dart';
import '../report_layout_actions.dart';
import '../report_strings_l10n.dart';
import '../usage_report_data.dart';
import '../widgets/bill_view.dart';

/// The documents a member prints from the Money tab: the self-service
/// letters (#494) and the month's bill (#133, ADR 0008). Split out of
/// `_MoneyScreenState` (#2494); it holds no screen state, only the [State]
/// the dialogs and snackbars belong to.
class MoneyMemberDocuments {
  MoneyMemberDocuments(this._state, this._ref);

  final State _state;
  final WidgetRef _ref;

  BuildContext get _context => _state.context;

  /// #494 — one of the member's self-service letter documents: quick
  /// in-app view, download, or share.
  Future<void> memberDoc(String docId, String period) =>
      printOrRetry(_context, 'member document', () => _memberDoc(docId, period),
          refresh: () => refreshLetterDocSources(_ref, docId));

  Future<void> _memberDoc(String docId, String period) async {
    await readDocumentPolicies(_ref); // #3742
    if (!_context.mounted) return;
    await warmLetterDocProviders(_ref, docId);
    if (!_context.mounted) return;
    final me = _ref.read(myMemberProvider).value;
    // the letter names the true person, whatever the pages show
    final names = await _ref.read(memberNamesAsSentProvider);
    if (me == null || !_context.mounted) return;
    // #496 — MY documents print in MY language chain.
    final language = resolveMemberReportLanguage(_ref,
        memberLocale:
            _ref.read(myMemberProvider).value?.preferredLocaleOverride ??
            _ref.read(myProfileProvider).value?.preferredLocale ?? '');
    final docL10n = l10nForLanguage(language);
    final document = ReportDocument.fromId(docId);
    if (document == ReportDocument.usage) {
      // #873 — the figures come from the statement and the records.
      await _ref.read(memberStatementProvider(me.id, period).future);
      // #2590 — printing the letter is the person's own action, so the month
      // is recorded explicitly first; the read itself writes nothing.
      final workspace = _ref.read(currentWorkspaceProvider).value;
      if (workspace != null) {
        await _ref
            .read(usageCommandProvider)
            .prepare(workspace.id, period, newRequestId());
        invalidateUsage(_ref);
      }
      await _ref.read(usageReadProvider(period).future);
      if (!_context.mounted) return;
    }
    // #3680 — the facts are read (awaited) for the letter being printed.
    final agreement =
        document == ReportDocument.agreement ? await readAgreementFacts(_ref) : null;
    final payments = document != ReportDocument.agreement &&
            document != ReportDocument.usage
        ? await readPaymentsFacts(_ref, period)
        : null;
    if (!_context.mounted) return;
    final data = _letterData(
        docId, period, docL10n, language,
        (id: me.id, name: names[me.id] ?? '', pct: me.subscriptionPct),
        agreement: agreement,
        payments: payments);
    final report = renderLetterDoc(_context, _ref,
        docId: docId, data: data, language: language);
    final title = switch (document) {
      ReportDocument.agreement => docL10n.reportDocAgreement,
      ReportDocument.usage => docL10n.reportDocUsage,
      _ => docL10n.reportDocPayments,
    };
    // #514 — the shared triad: quick view / save / share.
    await runReportActions(
      _context,
      _ref,
      keyPrefix: 'member-doc',
      logMessage: 'member report pdf failed',
      render: () => report,
      buildPdf: () async {
        final pdf = await letterDocPdf(_context, _ref,
            report: report,
            letter: PrintedLetter(kind: docId, title: title),
            layoutXml:
                letterLayoutXml(_ref, docId: docId, language: language, l10n: docL10n),
            data: data);
        return (bytes: pdf.bytes, fileName: pdf.fileName);
      },
    );
  }

  Map<String, Object?> _letterData(
    String docId,
    String period,
    AppLocalizations docL10n,
    String language,
    ({String id, String name, int pct}) who, {
    AgreementFacts? agreement,
    PaymentsFacts? payments,
  }) =>
      switch (ReportDocument.fromId(docId)) {
        ReportDocument.agreement => agreementReportData(
            reportStringsFor(_context, l10n: docL10n, localeName: language),
            agreement!,
            memberName: who.name,
            subscriptionPct: who.pct, reference: requireWorkspaceTaxReference(_ref), memberTerms: memberTermsFor(_ref, who.id)),
        ReportDocument.usage => usageReportData(_context, _ref,
            period: period,
            memberId: who.id,
            memberName: who.name,
            l10nOverride: docL10n,
            localeName: language),
        _ => paymentsReportData(
            reportStringsFor(_context, l10n: docL10n, localeName: language),
            payments!,
            period: period,
            memberName: who.name, reference: requireWorkspaceTaxReference(_ref), memberTerms: memberTermsFor(_ref, who.id)),
      };

  /// Prints the visible period's bill — the exact sections [BillView]
  /// shows via [buildBillSections] — by the design of the statement, like
  /// every other document (#133, ADR 0008).
  Future<void> exportBill(
    Statement statement, {
    required DateTime month,
    required String nowPeriod,
  }) =>
      printOrRetry(_context, 'bill',
          () => _exportBill(statement, month: month, nowPeriod: nowPeriod),
          refresh: () => memberNameReads.forEach(_ref.invalidate));

  Future<void> _exportBill(
    Statement statement, {
    required DateTime month,
    required String nowPeriod,
  }) async {
    await readDocumentPolicies(_ref); // #4522: the profiles the statement's clauses come from
    if (!_context.mounted) return;
    final context = _context;
    final l10n = context.l10n;
    final workspace = _ref.read(currentWorkspaceProvider).value;
    final member = _ref.read(myMemberProvider).value;
    if (workspace == null || member == null) return;
    // #3680 — the bill is printed from reads that answered, or not at all.
    final ledger = await _ref.read(myLedgerProvider.future);
    final pendingEvents = await _ref.read(eventsProvider.future);
    // #4892 — once an invoice covers the month, the bill prints what it still owes.
    final settlement = settlementOfPeriod(statement.period, member.id,
        await _ref.read(invoicesProvider.future),
        await _ref.read(invoiceMatchesProvider.future), currency: workspace.currencyCode);
    final memberName = (await _ref.read(memberNamesAsSentProvider))[member.id] ?? '';
    if (!context.mounted) return;
    final monthLabel = appFormatOf(context).dates(DateShape.monthYear).format(month);

    final facts = StatementFacts(
      statement: statement,
      workspaceName: workspace.name,
      memberName: memberName,
      periodLabel: monthLabel,
      currencyCode: workspace.currencyCode,
      workspace: workspace,
      memberTerms: memberTermsFor(_ref, member.id),
      settlement: settlement,
      printedAt: _ref.read(clockProvider).now(),
    );
    final data = statementReportData(
      reportStringsFor(context),
      facts,
      reference: requireWorkspaceTaxReference(_ref),
      bill: BillFacts(
        sections: buildBillSections(
          period: statement.period, memberId: member.id, ledger: ledger,
          pendingEvents: pendingEvents, nowPeriod: nowPeriod,
        ),
        words: billWordsOf(l10n, statement),
        timezone: workspace.timezone,
      ),
    );
    final docId = ReportDocument.statement.id;
    final language = l10n.localeName;
    final report = renderLetterDoc(context, _ref, docId: docId, data: data, language: language);
    await runReportActions(
      context,
      _ref,
      keyPrefix: 'bill-export',
      logMessage: 'bill PDF export failed',
      render: () => report,
      buildPdf: () async {
        final pdf = await letterDocPdf(_context, _ref,
            report: report,
            letter: PrintedLetter(kind: docId, title: l10n.billPdfTitle),
            layoutXml: letterLayoutXml(_ref, docId: docId, language: language, l10n: l10n),
            data: data);
        return (bytes: pdf.bytes, fileName: 'deskilo-bill-${statement.period}.pdf');
      },
    );
  }
}
