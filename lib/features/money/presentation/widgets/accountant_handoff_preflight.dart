// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/accountant_handoff.dart';
import 'handoff_period_check.dart';

/// How wide the hand-over is with the check of the period in it.
// content-fit: the table of a currency, a movement's name and an amount
const double _checkWidth = 480;

/// #5002 -- an amount as every money page writes it, in [currency].
String _amount(BuildContext context, int minor, String currency) =>
    appFormatOf(context).moneyIn(currency).formatMinor(minor);

String _handoffFindingLabel(AppLocalizations l10n, HandoffFinding f) =>
    switch (f.kind) {
      HandoffFindingKind.missingCurrency =>
        l10n.handoffMissingCurrency(f.subject),
      HandoffFindingKind.duplicateDocument =>
        l10n.handoffDuplicate(f.subject),
      HandoffFindingKind.orphanMatch =>
        l10n.handoffOrphanMatch(f.subject),
      HandoffFindingKind.rowCountMismatch =>
        l10n.handoffRowMismatch(f.subject),
      HandoffFindingKind.overpaid =>
        l10n.handoffOverpaid(f.subject),
      HandoffFindingKind.unsupportedCurrency =>
        l10n.handoffUnsupportedCurrency(f.subject),
      HandoffFindingKind.amountOutOfRange =>
        l10n.handoffAmountOutOfRange(f.subject),
    };

/// #1640 — before the accountant CSV is saved: what it holds, what it
/// left out, its totals per currency, and anything in the source that
/// disagrees. A blocking finding keeps Save disabled; nothing is
/// repaired here, only shown. True when the owner chose to save.
/// With a [check] the period is checked first: Save waits until it adds up,
/// or until the owner ticked to send the file all the same. [tillSales] says which sales at the till are not in the file.
Future<bool> showAccountantHandoffPreflight(
  BuildContext context,
  AccountantHandoff report, {
  HandoffPeriodCheck? check,
  Widget? tillSales,
}) async {
  final l10n = context.l10n;
  final textTheme = Theme.of(context).textTheme;
  final lines = <Widget>[
    Text(
      l10n.handoffIncluded(report.included),
      key: const ValueKey('handoff-included'),
    ),
    for (final e in report.excluded.entries)
      Text(
        l10n.handoffExcludedSettlements(e.value),
        key: ValueKey('handoff-excluded-${e.key}'),
      ),
    const SizedBox(height: AppSpacing.sm),
    for (final c in report.totals.entries) ...[
      Text(c.key, style: textTheme.titleSmall),
      for (final l in c.value.entries)
        Text(
          key: ValueKey('handoff-total-${c.key}-${l.key}'),
          l10n.dotPair(
            l.key == HandoffTotals.till
                ? l10n.handoffTillLines(l.value.count)
                : l10n.labelWithValue(
                    l.key == HandoffTotals.voided ? l10n.handoffVoided : l10n.handoffIssued,
                    '${l.value.count}',
                  ),
            _amount(context, l.value.grossMinor, c.key),
          ),
        ),
      if (report.payments[c.key] case final p?)
        Text(
          key: ValueKey('handoff-payments-${c.key}'),
          l10n.handoffPayments(
                _amount(context, p.confirmedMinor, c.key),
                _amount(context, p.pendingMinor, c.key),
              ),
        ),
    ],
    if (report.transfers case final t?)
      Text(
        l10n.handoffTransfersQuoted(t.files.length, t.deliveries.length),
        key: const ValueKey('handoff-transfers'),
      ),
    if (report.findings.isNotEmpty) ...[
      const SizedBox(height: AppSpacing.sm),
      for (final f in report.findings)
        ListTile(
          key: ValueKey('handoff-finding-${f.kind.name}-${f.subject}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(f.blocking ? Icons.block : Icons.info_outline),
          title: Text(_handoffFindingLabel(l10n, f)),
        ),
    ],
    if (!report.clean)
      Text(
        l10n.handoffBlocked,
        key: const ValueKey('handoff-blocked'),
        style: textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    if (tillSales != null) SizedBox(width: _checkWidth, child: tillSales),
    if (check != null)
      SizedBox(
        width: _checkWidth,
        child: HandoffPeriodCheckSection(check: check),
      ),
  ];
  if (check != null) unawaited(check.run());
  final save = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('handoff-preflight'),
      title: Text(l10n.handoffTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: lines,
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('accountant-handoff-preflight-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        if (check == null)
          _save(context, enabled: report.clean)
        else
          ListenableBuilder(
            listenable: check,
            builder: (context, _) => _save(
              context,
              enabled: report.clean && check.ready,
              confirm: check.confirm,
            ),
          ),
      ],
    ),
  );
  return save ?? false;
}

/// The Save button of the hand-over. It closes the hand-over with yes, after [confirm] agreed where there is one.
Widget _save(
  BuildContext context, {
  required bool enabled,
  Future<bool> Function()? confirm,
}) => FilledButton(
  key: const ValueKey('handoff-save'),
  onPressed: enabled
      ? () async {
          if (confirm != null && !await confirm()) return;
          if (context.mounted) Navigator.pop(context, true);
        }
      : null,
  child: Text(context.l10n.handoffSave),
);
