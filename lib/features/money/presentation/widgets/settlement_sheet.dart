// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #804/#831 — regroup a member's open invoices into ONE settlement
// document. #872 — runs as an assistant: choose, then a summary, then
// Finish — the same shape as the month-close wizard.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/page_spec.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/settle_invoices.dart';
import '../../domain/billing_rules.dart';
import '../../providers/money_providers.dart';
import '../customer_name_text.dart';
import '../invoice_status.dart';
import '../period_label.dart';
import 'command_unknown_dialog.dart';
import 'wizard_scaffold.dart';

/// Opens the settlement assistant (kept under its historical name).
Future<void> showSettlementSheet(BuildContext context, WidgetRef ref) =>
    settlementPage.open<void>(context, null);

/// #2388 — the settlement assistant as a page with a path.
final settlementPage = PageSpec<Null>(
  '/money/settlement',
  (_) => const _SettlementWizard(),
  fallback: '/money',
  fullscreenDialog: true,
);

class _SettlementWizard extends ConsumerStatefulWidget {
  const _SettlementWizard();

  @override
  ConsumerState<_SettlementWizard> createState() => _SettlementWizardState();
}

class _SettlementWizardState extends ConsumerState<_SettlementWizard> {
  String? _memberId;
  final _picked = <String>{};
  int _index = 0;
  bool _busy = false;
  String? _attemptKey;
  String? _requestId;

  /// Whether an answer to that request did not come.
  final _sent = SentRequests();

  /// #1449 — the eligibility rule itself lives in
  /// `application/settle_invoices.dart`, where it is a unit test rather
  /// than five conditions inside a builder.
  List<Invoice> _candidates(String memberId) => settlementCandidates(
        ref.watch(invoicingOverviewProvider).value?.open ??
            const <OpenInvoiceEntry>[],
        memberId,
      );

  Future<void> _settle(List<Invoice> chosen) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final memberId = _memberId;
    if (workspace == null || memberId == null || !isRegrouping(chosen)) {
      return;
    }
    setState(() => _busy = true);
    // The attempt's identity is drawn once per chosen set and kept across
    // "settle again": a regrouping that committed replays, it never doubles.
    final ids = chosen.map((i) => i.id).toList()..sort();
    final key = '$memberId|${ids.join(',')}';
    if (_attemptKey != key) {
      _attemptKey = key;
      _requestId = newRequestId();
    }
    final settlements = ref.read(settlementsProvider);
    // The write and the look-up that follows it are one decision (#1449):
    // what the person is told is the new document's NUMBER.
    final attempt = SettleAttempt(
      workspaceId: workspace.id,
      memberId: memberId,
      invoiceIds: ids,
      requestId: _requestId!,
    );
    var outcome = _sent.read(attempt.requestId, await settlements.settle(attempt));
    if (outcome is CommandUnreached<String> && !outcome.nothingDone && mounted) {
      var current = outcome;
      final resolved = await showCommandUnknownDialog<CommandOutcome<String>>(
        context,
        body: l10n.invoiceActionUnknownBody,
        check: () async {
          final looked = await settlements.look(attempt, current);
          if (looked is CommandUnreached<String>) {
            current = looked;
            return null;
          }
          return looked;
        },
      );
      if (resolved != null) outcome = resolved;
    }
    if (!mounted) return;
    final number = switch (outcome) {
      CommandDone(value: final number) => number,
      _ => null,
    };
    if (number == null) {
      setState(() => _busy = false);
      if (outcome is CommandRefused<String>) {
        TraceLogger.instance.error('money', 'settle invoices refused', error: outcome.refusal);
        // A definite refusal committed nothing: the next try is a new act.
        _attemptKey = null;
      }
      final stopped = outcome is CommandUnreached<String> && outcome.nothingDone;
      AppSnack.error(context, stopped ? l10n.failureServerTooSlow : l10n.workspaceGenericError);
      return;
    }
    ref
      ..invalidate(invoicingOverviewProvider)
      ..invalidate(invoicesProvider);
    if (!mounted) return;
    Navigator.of(context).pop();
    AppSnack.info(
      context,
      l10n.settlementDone(number),
      replace: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one shows the id, never a figure
    final open = ref.watch(invoicingOverviewProvider).value?.open ??
        const <OpenInvoiceEntry>[];
    final counts = <String, int>{};
    for (final entry in open) {
      if (mayRegroup(entry.invoice, entry.pendingMatch)) {
        counts.update(entry.invoice.memberId, (n) => n + 1,
            ifAbsent: () => 1);
      }
    }
    final eligible = [
      for (final e in counts.entries)
        if (e.value >= 2) e.key,
    ];
    final memberId = _memberId;
    final candidates =
        memberId == null ? const <Invoice>[] : _candidates(memberId);
    final chosen = [
      for (final invoice in candidates)
        if (_picked.contains(invoice.id)) invoice,
    ];
    final currency =
        appFormatOf(context).moneyIn(candidates.firstOrNull?.currency);
    final total = chosen.fold<int>(0, (sum, i) => sum + i.totalCents);
    final steps = <WizardStepSpec>[
      (name: 'pick', label: l10n.settlementStepPick),
      (name: 'summary', label: l10n.wizardStepSummary),
    ];
    final body = _index == 0
        ? ListView(children: [
            const SizedBox(height: AppSpacing.sm),
            if (eligible.isEmpty)
              Text(
                l10n.settlementNeedsTwo,
                style: theme.textTheme.bodySmall,
              )
            else ...[
              AppDropdownField<String>(
                key: const ValueKey('settlement-member'),
                value: memberId,
                label: l10n.invoiceMemberLabel,
                items: [for (final id in eligible) (id, customerNameText(context.l10n, names[id]))],
                onChanged: (v) => setState(() {
                  _memberId = v;
                  _picked.clear();
                }),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final invoice in candidates)
                CheckboxListTile(
                  key: ValueKey('settlement-pick-${invoice.id}'),
                  dense: true,
                  value: _picked.contains(invoice.id),
                  title: Text(invoice.number),
                  subtitle: Text([
                    invoicePeriodLabel(context, invoice),
                    invoiceKindLabel(l10n, invoice.kind),
                  ].join(' · ')),
                  secondary: Text(currency.formatMinor(invoice.totalCents)),
                  onChanged: (on) => setState(() {
                    if (on == true) {
                      _picked.add(invoice.id);
                    } else {
                      _picked.remove(invoice.id);
                    }
                  }),
                ),
              const Divider(),
              _totalRow(l10n, theme, currency.formatMinor(total)),
            ],
          ])
        : ListView(children: [
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.settlementSummaryHint,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final invoice in chosen)
              ListTile(
                dense: true,
                title: Text(invoice.number),
                subtitle: Text(invoicePeriodLabel(context, invoice)),
                trailing: Text(currency.formatMinor(invoice.totalCents)),
              ),
            const Divider(),
            _totalRow(l10n, theme, currency.formatMinor(total)),
          ]);
    return WizardScaffold(
      title: l10n.settlementAction,
      steps: steps,
      index: _index,
      body: body,
      onStepTap: (i) => setState(() => _index = i.clamp(0, chosen.length >= 2 ? 1 : 0)),
      onBack: () => setState(() => _index = 0),
      onNext: () => setState(() => _index = 1),
      nextEnabled: chosen.length >= 2,
      onFinish: () => _settle(chosen),
      finishKey: const ValueKey('settlement-submit'),
      finishLabel: l10n.settlementAction,
      finishEnabled: !_busy && chosen.length >= 2,
    );
  }

  Widget _totalRow(AppLocalizations l10n, ThemeData theme, String total) =>
      Row(children: [
        Expanded(
          child: Text(
            l10n.invoiceBalance,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        Text(total,
            key: const ValueKey('settlement-total'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ]);
}
