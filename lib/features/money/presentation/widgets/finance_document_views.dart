// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C4 — Me › Finances, one document at a time. A wide window reads
// the documents as rows: document and period, issuing workspace, document
// state and payment state, amount, Open and Export. A phone reads compact
// cards: the document and its date, then workspace, state and amount, with
// Open dominant and Export beside it. Never a horizontally scrolling
// accounting table. Document state and payment state are separate facts:
// an issued invoice can be unpaid, a credit note can be refunded. Export
// writes that one document's line to a CSV file — never a payment and
// never a delivery confirmation. C5: a compact card hides its amount (the
// currency stays) until its reveal action shows it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../core/ui/private_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/finance_overview.dart';
import '../../domain/finance_selection.dart';
import '../../providers/finance_selection_provider.dart';
import '../../providers/invoice_group_providers.dart';
import 'dev_label.dart';
import 'finance_claim_state.dart';
import 'finance_reference_row.dart';
import 'invoice_group_sheet.dart';
import 'own_finance_export_menu.dart';

/// The payment state, as the server derived it. A credit note nothing was
/// matched to is not an unpaid debt of mine: it is a credit not used yet.
String financePaymentStateText(AppLocalizations l10n, FinanceInvoice invoice) =>
    switch (invoice.state) {
      FinanceState.open when invoice.isCreditNote =>
        l10n.financesStateCreditOpen,
      FinanceState.open => l10n.financesStateUnpaid,
      FinanceState.awaitingValidation => l10n.financesAwaitingValidation,
      FinanceState.partiallyPaid => l10n.financesPartlyPaid,
      FinanceState.paid => l10n.financesStatePaid,
      FinanceState.refunded => l10n.refStatusRefunded,
      FinanceState.closed => l10n.financesStateClosed,
    };

/// The amount a document shows: what remains while owed, else its face.
int _shownAmount(FinanceInvoice i) =>
    i.state.owed ? i.remainingCents : i.totalCents;

/// The documents of one list, as rows or as cards by the width they get.
class FinanceDocumentList extends StatelessWidget {
  const FinanceDocumentList({
    super.key,
    required this.invoices,
    required this.documents,
    required this.now,
    required this.onOpen,
    this.isDev = false,
  });

  final List<FinanceInvoice> invoices;

  /// Opens a document in its own workspace (the screen decides how).
  final ValueChanged<FinanceInvoice> onOpen;

  /// The overview the documents come from: a document's Export carries its
  /// coverage (a host that did not answer is noted inside the file).
  final FinanceOverview documents;
  final DateTime now;

  /// Development documents: tinted and labelled DEV.
  final bool isDev;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = WindowClass.ofWidth(box.maxWidth).atLeast(WindowClass.expanded);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide && invoices.isNotEmpty) const _RowsHeader(),
          // Keyed by the qualified id: two hosts' equal local ids in
          // different workspaces are two documents (#2557 C5).
          for (final invoice in invoices)
            KeyedSubtree(
              key: ValueKey((invoice.networkId, invoice.id)),
              child: _FinanceDocument(
                invoice: invoice,
                documents: documents,
                now: now,
                isDev: isDev,
                wide: wide,
                onOpen: onOpen,
              ),
            ),
        ],
      );
    },
  );
}

class _RowsHeader extends StatelessWidget {
  const _RowsHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      key: const ValueKey('finances-rows-header'),
      padding: const EdgeInsets.only(
        left: AppSpacing.md,
        right: AppSpacing.md,
        bottom: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(l10n.financesColumnDocument, style: style),
          ),
          Expanded(
            flex: 3,
            child: Text(l10n.financesColumnWorkspace, style: style),
          ),
          Expanded(
            flex: 4,
            child: Text(l10n.financesColumnState, style: style),
          ),
          Expanded(
            flex: 2,
            child: Text(
              l10n.financesColumnAmount,
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
          const SizedBox(width: _actionsWidth),
        ],
      ),
    );
  }
}

/// The room Open, Export and Add to a group take at the end of a row.
const double _actionsWidth = 240;

class _FinanceDocument extends ConsumerWidget {
  const _FinanceDocument({
    required this.invoice,
    required this.documents,
    required this.now,
    required this.isDev,
    required this.wide,
    required this.onOpen,
  });

  final FinanceInvoice invoice;
  final FinanceOverview documents;
  final DateTime now;
  final bool isDev;
  final bool wide;
  final ValueChanged<FinanceInvoice> onOpen;

  /// When it is due (or how late), while owed; else the day it was issued.
  Widget _period(
    BuildContext context, {
    required bool overdue,
    required TextStyle? muted,
  }) {
    final theme = Theme.of(context);
    final format = personalFormatOf(context).dates(DateShape.date);
    final due = invoice.dueOn;
    return invoice.state.owed && due != null
        ? Text(
            financeDueText(context.l10n, invoice, format.format(due), now),
            style: theme.textTheme.bodySmall?.copyWith(
              color: overdue
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          )
        : Text(
            format.format(personalFormatOf(context).wall(invoice.issuedAt)),
            style: muted,
          );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) =>
      OwnFinanceExportMenu.export(
        context,
        ref,
        documents: documents.where(
          (i) => i.id == invoice.id && i.networkId == invoice.networkId,
        ),
        label: '${invoice.workspaceName} ${invoice.number}',
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overdue = invoice.overdueAt(now);
    final devTone = AppEnvironmentColors.developmentOf(theme.brightness);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final period = _period(context, overdue: overdue, muted: muted);
    final workspace = isDev
        ? DevLabel(name: invoice.workspaceName, small: true)
        : Text(
            invoice.workspaceName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          );
    final states = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        _StateChip(
          invoice.isCreditNote
              ? l10n.financesTypeCreditNote
              : l10n.invoicePdfTitle,
        ),
        _StateChip(financePaymentStateText(l10n, invoice)),
        if (invoice.reminderCount > 0 && invoice.state.owed)
          _StateChip(l10n.financesRemindedTimes(invoice.reminderCount)),
        FinanceClaimState(invoice),
      ],
    );
    final amount = Text(
      personalFormatOf(context)
          .moneyNamed(invoice.currency)
          .formatMinor(_shownAmount(invoice)),
      textAlign: TextAlign.end,
      style: theme.textTheme.titleSmall?.strong.copyWith(
        color: overdue ? scheme.error : null,
      ),
    );
    final number = Text(
      invoice.number,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall,
    );
    final export = IconButton(
      key: ValueKey('finances-export-${invoice.id}'),
      tooltip: l10n.financesExportDocument,
      icon: const Icon(Icons.download_outlined),
      onPressed: invoice.target == null ? null : () => _export(context, ref),
    );
    final Widget body = wide
        ? Row(
            children: [
              _SelectBox(invoice),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [number, period, FinanceReferenceRow(invoice)],
                ),
              ),
              Expanded(flex: 3, child: workspace),
              Expanded(flex: 4, child: states),
              Expanded(flex: 2, child: amount),
              SizedBox(
                width: _actionsWidth,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton.tonal(
                      key: ValueKey('finances-open-${invoice.id}'),
                      onPressed: invoice.target == null ? null : () => onOpen(invoice),
                      child: Text(l10n.financesOpenDocument),
                    ),
                    export,
                    _GroupButton(invoice),
                  ],
                ),
              ),
            ],
          )
        : InkWell(
            key: ValueKey('finances-open-${invoice.id}'),
            onTap: invoice.target == null ? null : () => onOpen(invoice),
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.md,
                top: AppSpacing.md,
                bottom: AppSpacing.md,
              ),
              child: Row(
                children: [
                  _SelectBox(invoice),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        number,
                        period,
                        Padding(
                          padding: const EdgeInsets.only(
                            top: AppSpacing.xxs,
                            bottom: AppSpacing.xs,
                          ),
                          child: workspace,
                        ),
                        states,
                        FinanceReferenceRow(invoice),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _CardAmount(invoice, amount),
                  export,
                  _GroupButton(invoice),
                ],
              ),
            ),
          );
    return Card(
      key: ValueKey('finances-invoice-${invoice.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      clipBehavior: Clip.antiAlias,
      color: isDev ? devTone.withValues(alpha: .10) : null,
      shape: isDev
          ? RoundedRectangleBorder(
              borderRadius: AppRadius.lgAll,
              side: BorderSide(color: devTone.withValues(alpha: .55)),
            )
          : null,
      child: wide
          ? Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: body,
            )
          : body,
    );
  }
}

/// #3556 (1b) — a payable invoice is selected for a payment; one of
/// another business or currency than the selection cannot join it.
class _SelectBox extends ConsumerWidget {
  const _SelectBox(this.invoice);

  final FinanceInvoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FinanceSelection.selectable(invoice)) return const SizedBox.shrink();
    final selection = ref.watch(financeSelectionControllerProvider);
    final held = selection.holds(invoice);
    return Checkbox(
      key: ValueKey('finances-select-${invoice.id}'),
      semanticLabel: context.l10n.financesSelectInvoice(invoice.number),
      value: held,
      onChanged: held || selection.accepts(invoice)
          ? (_) => ref
                .read(financeSelectionControllerProvider.notifier)
                .toggle(invoice)
          : null,
    );
  }
}

/// #3556 — files the document in my own groups, where its installation can
/// be told; nothing otherwise.
class _GroupButton extends ConsumerWidget {
  const _GroupButton(this.invoice);

  final FinanceInvoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupRef = ref.watch(invoiceRefResolverProvider)(invoice);
    if (groupRef == null) return const SizedBox.shrink();
    return IconButton(
      key: ValueKey('finances-group-${invoice.id}'),
      tooltip: context.l10n.financesGroupAdd,
      icon: const Icon(Icons.create_new_folder_outlined),
      onPressed: () => showInvoiceGroupSheet(context, invoice, groupRef),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      ReadOnlyChip(label: label, compact: true);
}

/// #2557 C5 / #2552 XPRIV-01 — a phone is read where others can see it: a
/// compact card's amount waits to be revealed (the currency stays).
class _CardAmount extends StatelessWidget {
  const _CardAmount(this.invoice, this.amount);

  final FinanceInvoice invoice;
  final Widget amount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PrivateValue(
      revealKey: ValueKey('finances-amount-${invoice.id}'),
      maskedText: l10n.financesAmountMasked(invoice.currency),
      hiddenLabel: l10n.financesAmountHidden,
      showLabel: l10n.financesShowAmount,
      hideLabel: l10n.financesHideAmount,
      child: amount,
    );
  }
}

/// #3659 — the due line on the issuing business's day: late, due, or its
/// calendar unknown; the business's zone named when it is not the device's.
String financeDueText(
  AppLocalizations l10n,
  FinanceInvoice invoice,
  String date,
  DateTime now,
) {
  final text = invoice.dueDayUnknownAt(now)
      ? l10n.financesDueCalendarUnknown(date)
      : invoice.overdueAt(now)
      ? l10n.financesOverdueSince(date)
      : invoice.dueTodayAt(now)
      ? l10n.invoicingStatusDueToday
      : l10n.financesDueOn(date);
  final zone = zoneToNameAt(now, invoice.timezone);
  return zone == null ? text : l10n.financesDueInZone(text, zone);
}
