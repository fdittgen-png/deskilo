// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-e -- how "Invoice the month" ended, honestly: what was issued, what
// waits for a validation, what was not done and WHY (the refusal in the words
// the issue form uses, with a Fix when a detail is missing), and a retry for
// those that can be retried. Nothing is claimed that the server did not
// record; no e-mail and no notification is ever mentioned.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/kit/result_page.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_month.dart';
import '../../application/issue_month_readiness.dart';
import '../../domain/invoice_missing.dart';
import '../../providers/money_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/invoice_issue_runner.dart';
import 'customer_details_way.dart';
import 'invoice_month_parts.dart';

class MonthResultView extends ConsumerWidget {
  const MonthResultView({
    super.key,
    required this.report,
    required this.entries,
    required this.currency,
    required this.workspaceId,
    required this.busy,
    required this.onRetry,
    required this.onFixCustomer,
    required this.onFixBusiness,
  });

  final MonthIssueReport report;
  final List<ToInvoiceEntry> entries;
  final String currency;
  final String workspaceId;
  final bool busy;
  final VoidCallback onRetry;
  final Future<void> Function(String memberId) onFixCustomer;
  final Future<void> Function(List<String> missing) onFixBusiness;

  static bool _isEssentialKey(String key) =>
      key.startsWith('seller_') ||
      key.startsWith('buyer_') ||
      key.startsWith('vat_') ||
      switch (InvoiceMissing.fromWire(key)) {
        InvoiceMissing.exemptionReason || InvoiceMissing.viesUnverified => true,
        _ => false,
      };

  /// The missing essentials DKI01's DETAIL names, a comma-separated list
  /// (none when it names none).
  List<String> _missingIn(Object error) => [
    for (final key in (refusalCodeOf(error).details ?? '').split(','))
      if (_isEssentialKey(key.trim())) key.trim(),
  ];

  /// What to say of a refused customer, in the issue form's own words, and
  /// the essentials to fix when that is what refused it.
  ({String text, List<String> missing}) _reasonOf(
    AppLocalizations l10n,
    String memberId,
  ) {
    final error = report.refusalOf(memberId);
    if (error == null) {
      return (text: l10n.invoiceMonthNotIssued, missing: const []);
    }
    final text = invoiceRefusalText(
      l10n,
      error,
      fallback: l10n.invoiceMonthNotIssued,
    );
    // #3811 — DKI01 is the essentials refusal; its DETAIL names them.
    final missing = refusalCodeOf(error).code == DkCode.dki01
        ? _missingIn(error)
        : const <String>[];
    return (
      text: missing.isEmpty
          ? text
          : '$text\n${monthMissingWords(l10n, missing)}',
      missing: missing,
    );
  }

  Widget _fixFor(AppLocalizations l10n, String id, List<String> missing) =>
      TextButton(
        key: ValueKey('invoice-month-result-fix-$id'),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: busy
            ? null
            : () => missing.every(isBusinessEssential)
                  ? onFixBusiness(missing)
                  : onFixCustomer(id),
        child: Text(l10n.invoiceMonthFix),
      );

  /// What was not done, each with the words of why and, when a detail is
  /// missing, a Fix beside it. A person who may not change the business
  /// ([mayFixBusiness]) reads who can enter its details instead, and a customer whose details nobody here can enter
  /// ([mayFixCustomer]) has the words alone.
  ({List<ResultLine> lines, List<Widget?> fixes}) _notDone(
    AppLocalizations l10n,
    String Function(String) nameOf, {
    required bool mayFixBusiness,
    required bool Function(String memberId) mayFixCustomer,
  }) {
    final lines = <ResultLine>[];
    final fixes = <Widget?>[];
    for (final id in report.notDone) {
      final reason = report.unknown.contains(id)
          ? (text: l10n.invoiceMonthUnknown, missing: const <String>[])
          : report.stopped.contains(id)
          ? (text: l10n.failureServerTooSlow, missing: const <String>[])
          : _reasonOf(l10n, id);
      final business = reason.missing.isNotEmpty && reason.missing.every(isBusinessEssential);
      final askOwner = !mayFixBusiness && business;
      lines.add((
        title: nameOf(id),
        detail: askOwner ? '${reason.text}\n${l10n.sellerFactsOwner}' : reason.text,
        outcome: '',
      ));
      fixes.add(
        reason.missing.isEmpty || askOwner || (!business && !mayFixCustomer(id)) ? null : _fixFor(l10n, id, reason.missing),
      );
    }
    return (lines: lines, fixes: fixes);
  }

  /// How it ended: nothing issued is the alert; some not done is the warning.
  ResultTone get _tone => report.issued.isEmpty && report.held.isEmpty
      ? ResultTone.failed
      : report.notDone.isEmpty
      ? ResultTone.ok
      : ResultTone.partial;

  String _title(AppLocalizations l10n) => switch (_tone) {
    ResultTone.failed => l10n.invoiceMonthResultNone,
    ResultTone.ok => l10n.invoiceMonthResultTitle(report.issued.length),
    ResultTone.partial => l10n.invoiceMonthResultPartial(
      report.issued.length,
      report.lines.length,
    ),
  };

  /// Retry is for those the server refused, was too slow for, or whose answer
  /// was lost; a request a validator declined is not asked again.
  Widget? _retry(AppLocalizations l10n) {
    final onlyLost = report.refused.isEmpty && report.stopped.isEmpty;
    if (onlyLost && report.unknown.isEmpty) return null;
    return FilledButton.tonal(
      key: const ValueKey('invoice-month-retry'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      onPressed: busy ? null : onRetry,
      child: Text(
        onlyLost ? l10n.invoiceMonthCheckAgain : l10n.invoiceMonthRetry,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = ref.watch(appFormatProvider).moneyIn(currency);
    final byId = {for (final e in entries) e.memberId: e};
    String nameOf(String id) => byId[id]?.name ?? id;
    String amount(String id) => money.formatMinor(byId[id]?.totalCents ?? 0);
    // #4737 -- each issued invoice by its number, read from the archive the issue refreshed
    final numbers = {
      for (final i in ref.watch(shownInvoicesProvider).value ?? const <Invoice>[]) i.id: i.number, // empty-ok: no number until read
    };
    String issuedDetail(String id) => switch (report.lines[id]?.outcome) {
      CommandDone(:final value) when (numbers[value] ?? '').isNotEmpty => '${numbers[value]} · ${amount(id)}',
      _ => amount(id),
    };
    final notDone = _notDone(
      l10n,
      nameOf,
      mayFixBusiness: MoneyViewData.mayChangeLegalIdentity(ref),
      mayFixCustomer: (id) => customerDetailsWay(ref.watch, workspaceId, id) != CustomerDetailsWay.none,
    );
    return ResultPage(
      key: const ValueKey('invoice-month-result'),
      tone: _tone,
      title: _title(l10n),
      subtitle: report.issued.isEmpty
          ? l10n.invoiceMonthResultNoneSubtitle
          : l10n.invoiceMonthResultSubtitle(report.issued.length),
      done: [
        for (final id in report.issued)
          (
            title: nameOf(id),
            detail: issuedDetail(id),
            outcome: l10n.invoiceMonthIssued,
          ),
        for (final id in report.held)
          (
            title: nameOf(id),
            detail: amount(id),
            outcome: l10n.invoiceMonthHeld,
          ),
      ],
      notDone: notDone.lines,
      notDoneActions: notDone.fixes,
      notDoneHeading: l10n.invoiceMonthNotDone,
      staysNote: l10n.invoiceMonthStays,
      doneLabel: l10n.invoiceMonthDone,
      onDone: () => Navigator.of(context).maybePop(),
      secondaryAction: _retry(l10n),
    );
  }
}
