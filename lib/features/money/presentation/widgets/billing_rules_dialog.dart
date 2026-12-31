// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/billing_rules.dart';
import '../../providers/billing_run_overview_providers.dart';
import '../../providers/money_providers.dart';
import '../invoicing/invoicing_home.dart';
import '../invoicing/invoicing_home_parts.dart';
import '../invoicing/not_issued_list.dart';

/// Owner dialog for the two automatic invoice runs (#802).
///
/// The subscription is paid in advance, so its invoice has to exist
/// before the month it covers; what the month actually cost can only be
/// invoiced once it is over. Both dates are the owner's decision, and
/// both are decisions they have to be able to defend to a member — so
/// this dialog states the resulting DATE rather than leaving them to
/// work it out from a number of days.
Future<void> showBillingRulesDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final rules = await ref.read(billingRulesProvider.future);
  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    builder: (context) => _BillingDialog(initial: rules),
  );
}

class _BillingDialog extends ConsumerStatefulWidget {
  const _BillingDialog({required this.initial});

  final BillingRules initial;

  @override
  ConsumerState<_BillingDialog> createState() => _BillingDialogState();
}

class _BillingDialogState extends ConsumerState<_BillingDialog> {
  late BillingRules _rules = widget.initial;
  bool _busy = false;

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRulesRepositoryProvider)
          .setBillingRules(workspace.id, _rules, read: widget.initial);
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'set billing rules failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _busy = false);
      // #4674 — DK409: someone changed the rules meanwhile; nothing was saved, what was chosen stays on screen.
      AppSnack.error(
        context,
        knownRefusalOf(e) == KnownRefusal.changedMeanwhile ? l10n.workspaceSettingsConflict : l10n.workspaceGenericError,
      );
      return;
    }
    ref.invalidate(billingRulesProvider);
    if (!mounted) return;
    Navigator.of(context).pop();
    AppSnack.info(
      context,
      l10n.billingRulesSaved,
      replace: true,
    );
  }

  /// "Issued on 28 August for September" — the sentence the number
  /// actually means, computed on the workspace clock for the month
  /// that is coming next.
  String _whenLine(AppLocalizations l10n) {
    final today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    var nextMonth = DateTime(today.year, today.month + 1);
    // the day for the coming month is over: the next one is for the month after
    if (subscriptionIssueDay(nextMonth, _rules).isBefore(today)) {
      nextMonth = DateTime(today.year, today.month + 2);
    }
    final issue = subscriptionIssueDay(nextMonth, _rules);
    final when = l10n.billingSubscriptionWhen(
          appFormatOf(context).dates(DateShape.monthDay).format(issue),
          appFormatOf(context).dates(DateShape.month).format(nextMonth),
        );
    return _rules.subscriptionAdvanceDays == 0 ? l10n.dotPair(l10n.billingFirstOfMonth, when) : when;
  }

  /// When the last run was, how many it issued and how many not, which opens the list. A failed read is said, with Try
  /// again, and nothing is said while it is read.
  Widget _lastRun(AppLocalizations l10n) => switch (ref.watch(billingRunOverviewProvider)) {
    AsyncError() => InvoicingFailedSource( // #4414 kept: the named source with its Try again
      source: InvoicingSource.notIssued,
      onRetry: () => readRunsAgain(ref),
    ),
    AsyncData(:final value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          switch (value.lastRun) {
            null => l10n.billingNoRunYet,
            final run => l10n.billingLastRun(
              appFormatOf(context).dates(DateShape.monthDay).format(run.day ?? ref.read(businessDateOfProvider)(run.ranAt)),
              run.issued,
            ),
          },
          key: const ValueKey('billing-last-run'),
        ),
        ?_missedLine(l10n, value),
      ],
    ),
    _ => const SizedBox.shrink(),
  };

  /// How many the last run could not issue. It opens the list whenever that holds anything, also what an earlier run or a
  /// planned expense left there; once the list is empty the number stays as a plain figure of that run.
  Widget? _missedLine(AppLocalizations l10n, BillingRunOverview overview) {
    final missed = overview.lastRun?.notIssued ?? 0;
    if (overview.isEmpty) return missed == 0 ? null : Text(l10n.billingLastRunMissed(missed));
    return TextButton(
      key: const ValueKey('billing-last-run-missed'),
      onPressed: () => showNotIssued(context),
      child: Text(missed == 0 ? l10n.notIssuedShow : l10n.billingLastRunMissed(missed)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final subscriptionOn =
        features.contains(WorkspaceFeature.subscriptionInvoices);
    final usageOn = features.contains(WorkspaceFeature.usageInvoices);
    return AlertDialog(
      title: Text(l10n.billingRulesTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                  l10n.billingSubscriptionSection,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              HelpDot(l10n.billingRulesTitle,
                anchor: HelpAnchor.billingSchedule,
              ),
            ]),
            if (!subscriptionOn)
              Text(
                l10n.billingSubscriptionOff,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            SwitchListTile(
              key: const ValueKey('billing-subscription-auto'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.billingSubscriptionAuto),
              value: _rules.subscriptionAuto,
              onChanged: (v) => setState(
                  () => _rules = _rules.copyWith(subscriptionAuto: v)),
            ),
            Row(children: [
              Expanded(
                child: Text(l10n.billingAdvanceDays),
              ),
              AppCompactDropdown<int>(
                key: const ValueKey('billing-advance-days'),
                value: _rules.subscriptionAdvanceDays,
                semanticLabel: l10n.billingAdvanceDays,
                items: [
                  for (final v in const [0, 1, 2, 3, 5, 7, 10, 14, 21, 28]) (v, v.toString()),
                ],
                onChanged: (v) => setState(() => _rules =
                    _rules.copyWith(subscriptionAdvanceDays: v)),
              ),
            ]),
            Text(
              _whenLine(l10n),
              key: const ValueKey('billing-when-line'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            _lastRun(l10n),
            const Divider(height: 24),
            Text(
              l10n.billingUsageSection,
              style: theme.textTheme.titleSmall,
            ),
            if (!usageOn)
              Text(
                l10n.billingUsageOff,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            SwitchListTile(
              key: const ValueKey('billing-usage-auto'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.billingUsageAuto),
              value: _rules.usageAuto,
              onChanged: (v) =>
                  setState(() => _rules = _rules.copyWith(usageAuto: v)),
            ),
            SwitchListTile(
              key: const ValueKey('billing-usage-zero'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.billingUsageWhenZero),
              // The point of a zero invoice is that it is a receipt, not
              // a demand: the member is told the subscription covered
              // everything, instead of wondering whether one is missing.
              subtitle: Text(l10n.billingUsageWhenZeroHint),
              value: _rules.usageWhenZero,
              onChanged: (v) =>
                  setState(() => _rules = _rules.copyWith(usageWhenZero: v)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('billing-rules-dialog-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('billing-rules-save'),
          onPressed: _busy ? null : _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
