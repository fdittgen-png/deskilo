// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/invoice_due.dart';
import '../../domain/money_face.dart';
import '../../providers/money_face_controller.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart' show workspaceIsEu;
import '../invoice_journey.dart' show InvoiceJourney;
import '../invoice_status.dart';
import '../period_label.dart';
import 'invoice_detail_sheet.dart';
import 'invoice_journey_bar.dart';
import 'invoice_journey_view.dart';
import 'invoice_overview.dart';
import 'invoice_remaining_column.dart';
import 'open_invoice_card.dart';

/// #720 — the Invoices face lists MY documents right there, newest
/// first, each opening the same detail sheet the register uses. An OPEN
/// invoice says when it is due (or since when it is overdue, #726) and
/// carries the one action that matters: pay. RLS already scopes
/// [invoicesProvider] to what the caller may read; the client filter to
/// the subject only keeps an issuer's own face about THEM.
class MyInvoicesList extends ConsumerWidget {
  const MyInvoicesList({
    super.key,
    required this.memberId,
    required this.exposure,
  });

  final String memberId;
  final InvoiceExposure exposure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Erroneous (voided) invoices stay out of a member's face, as they
    // do in the register's member view (0072): the replacement is the
    // document that counts.
    // #831 — a regrouped source nests under its settlement.
    final fold = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.settlementFold);
    // #3680 — "no invoices yet" is said of a list that was read; the
    // statuses wait for the matches and reminders.
    final invoicesAsync = ref.watch(shownInvoicesProvider);
    final matchesAsync = ref.watch(invoiceMatchesProvider);
    final remindersAsync = ref.watch(invoiceRemindersProvider);
    final joinedAsync = ref.watch(joinedRecordsProvider);
    final standIn = ReadsAnswer.of([invoicesAsync, matchesAsync, remindersAsync, joinedAsync])
        .standIn(
          onRetry: () => ref
            ..invalidate(invoicesProvider)
            ..invalidate(invoiceMatchesProvider)
            ..invalidate(invoiceRemindersProvider)
            ..invalidate(workspaceMembersProvider),
        );
    if (standIn != null) return standIn;
    final invoices = _myInvoicesOf(invoicesAsync.requireValue, joinedAsync.requireValue.recordsOf(memberId), fold: fold);
    final matches = matchesAsync.requireValue;
    final reminders = remindersAsync.requireValue;
    if (invoices.isEmpty) {
      return Padding(
        key: const ValueKey('my-invoices-empty'),
        padding: AppSpacing.mdAll,
        child: Text(
          l10n.moneyNoInvoicesYet,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final invoice in invoices)
          _row(context, ref, invoice, (
            match: matches[invoice.id],
            // The credit notes are read from the whole archive, not from the member's visible list.
            status: invoiceLifecycleOf(invoice, matches[invoice.id],
                all: invoicesAsync.requireValue, matches: matches),
          ), reminders[invoice.id]),
      ],
    );
  }

  /// One invoice of the member as it stands: its state, its journey and what
  /// they can do.
  Widget _row(
    BuildContext context,
    WidgetRef ref,
    Invoice invoice,
    ({InvoiceMatch? match, InvoiceLifecycle status}) standing,
    ({int count, DateTime last})? reminder,
  ) {
    final (:match, :status) = standing;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    final today = ref.watch(invoicingBusinessProvider).dayOf(ref.watch(clockProvider).now());
    final open = status == InvoiceLifecycle.open && invoice.totalCents > 0;
    final days = exposure.daysToTerm(invoice, today);
    final overdue = open && dueStateOf(days) == DueState.late;
    // #812 — the journey: the bar and "your move" on the row itself; the
    // facts line keeps its due/overdue count (#726) beside them.
    final journey = watchInvoiceJourney(
      ref,
      invoice,
      match: match,
      reminder: reminder,
    );
    final dueLine = !open
        ? null
        : overdue
            ? (l10n.moneyOverdueBy(-days))
            : dueStateOf(days) == DueState.dueToday
            ? l10n.invoicingStatusDueToday
            : (l10n.moneyDueIn(days));
    final facts = Text(
      [
        invoicePeriodLabel(context, invoice),
        dateFormat.format(invoice.issuedAt),
        ?dueLine,
        if (reminder != null)
          l10n.moneyRemindedTimes(reminder.count),
      ].join(' · '),
      style: overdue ? TextStyle(color: theme.colorScheme.error) : null,
    );
    final card = Card(
      child: ListTile(
        key: ValueKey('my-invoice-${invoice.id}'),
        onTap: () => MyInvoicesList.open(context, ref, invoice, match),
        title: Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              invoice.number,
              style: invoice.isVoided
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
            invoiceStatusChip(context, status),
          ],
        ),
        subtitle: journey == null
            ? facts
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ..._rail(journey),
                  const SizedBox(height: AppSpacing.xs),
                  facts,
                  const SizedBox(height: AppSpacing.xs),
                  InvoiceMoveLine(
                    journey: journey,
                    invoice: invoice,
                    match: match,
                    issuer: false,
                  ),
                ],
              ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            appFormatOf(context).moneyIn(invoice.currency).formatMinor(invoice.totalCents),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (open)
            IconButton(
              key: ValueKey('my-invoice-pay-${invoice.id}'),
              tooltip: l10n.moneyPayNow,
              icon: Icon(Icons.payments_outlined,
                  color: overdue ? theme.colorScheme.error : null),
              onPressed: () => ref
                  .read(moneyFaceControllerProvider.notifier)
                  .show(MoneyFace.payments),
            ),
        ]),
      ),
    );
    // #831 — the regrouped sources under their settlement, PDF only.
    if (invoice.settles.isEmpty) return card;
    final all = ref.read(shownInvoicesProvider).requireValue;
    final currency = appFormatOf(context).moneyIn(invoice.currency);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        for (final source in invoice.settles)
          FoldedSourceRow(
            key: ValueKey('my-invoice-folded-${source.invoiceId}'),
            keyPrefix: 'my-invoice-folded',
            source: source,
            settlement: invoice,
            full: all.where((i) => i.id == source.invoiceId).firstOrNull,
            currency: currency,
          ),
      ],
    );
  }

  /// Opens [invoice] in the detail sheet the register uses, as its payer.
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    Invoice invoice,
    InvoiceMatch? match,
  ) async {
    final country = ref.read(currentWorkspaceProvider).value?.countryCode ?? '';
    final reminder = ref.read(invoiceRemindersProvider).value?[invoice.id];
    await showInvoiceDetailSheet(
      context,
      ref: ref,
      view: InvoiceDetailView(
        invoice: invoice,
        match: match,
        settledByNumber: settledByNumberOf(
            invoice, ref.read(shownInvoicesProvider).requireValue),
        canIssue: mayIssueInvoices(ref),
        isEu: workspaceIsEu(ref, country),
        payer: true,
        reminder: reminder,
        journey: readInvoiceJourney(
          ref,
          invoice,
          match: match,
          reminder: reminder,
        ),
      ),
    );
  }

  /// #3285 — the four steps only while a move is left on the invoice.
  static List<Widget> _rail(InvoiceJourney journey) => journey.closed
      ? const []
      : [
          const SizedBox(height: AppSpacing.xs),
          InvoiceJourneyBar(journey: journey),
        ];

}

/// #3627 — my invoices as the Invoices face lists them: issued to one of my [records],
/// voided ones and (with [fold]) regrouped sources left out, newest first.
List<Invoice> _myInvoicesOf(List<Invoice> all, Set<String> records, {required bool fold}) => all
    .where((i) => records.contains(i.memberId) && !i.isVoided && !(fold && i.isFolded))
    .toList()
  ..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));

/// #3627 (desk M8) — the Invoices face at the desk: my invoices as a records
/// table — number, period, issued, status and amount, the total per currency
/// under the amount — each opening the detail sheet the list opens.
class MyInvoicesTable extends ConsumerWidget {
  const MyInvoicesTable({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final invoicesAsync = ref.watch(shownInvoicesProvider);
    final matchesAsync = ref.watch(invoiceMatchesProvider);
    final joinedAsync = ref.watch(joinedRecordsProvider);
    final standIn = ReadsAnswer.of([invoicesAsync, matchesAsync, joinedAsync]).standIn(
      onRetry: () => ref
        ..invalidate(invoicesProvider)
        ..invalidate(invoiceMatchesProvider)
        ..invalidate(workspaceMembersProvider),
    );
    if (standIn != null) return standIn;
    final fold = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.settlementFold);
    final invoices = _myInvoicesOf(
      invoicesAsync.requireValue,
      joinedAsync.requireValue.recordsOf(memberId),
      fold: fold,
    );
    final matches = matchesAsync.requireValue;
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    String status(Invoice i) =>
        invoiceLifecycleLabel(l, invoiceLifecycleOf(i, matches[i.id],
            all: invoicesAsync.requireValue, matches: matches));
    return RecordsTable<Invoice>(
      tableId: 'my-invoices',
      rows: invoices,
      keyOf: (i) => i.id,
      searchText: (i) => '${i.number} ${invoicePeriodLabel(context, i)}',
      onOpen: (i) => MyInvoicesList.open(context, ref, i, matches[i.id]),
      cardBuilder: (context, i) => ListTile(
        title: Text(i.number),
        trailing: Text(format.moneyIn(i.currency).formatMinor(i.totalCents)),
      ),
      empty: Center(child: Text(l.moneyNoInvoicesYet)),
      initialQuery: const RecordsQuery(sortColumn: 'issued', ascending: false),
      amountOf: (i) => (currency: i.currency, minor: i.totalCents),
      amountColumn: 'amount',
      formatAmount: (code, minor) => format.moneyIn(code).formatMinor(minor),
      columns: [
        RecordColumn(
          id: 'number',
          label: l.invoicingColInvoice,
          kind: RecordColumnKind.documentNumber,
          flex: 2,
          hideable: false,
          sortKey: (i) => DocumentNumber(i.number),
          cell: (_, i) => Text(i.number),
        ),
        RecordColumn(
          id: 'period',
          label: l.invoiceRegisterPeriodColumn,
          rank: 3,
          flex: 2,
          sortKey: (i) => i.period ?? '',
          cell: (context, i) => Text(invoicePeriodLabel(context, i)),
        ),
        RecordColumn(
          id: 'issued',
          label: l.invoiceMonthIssued,
          kind: RecordColumnKind.date,
          rank: 1,
          flex: 2,
          sortKey: (i) => i.issuedAt,
          cell: (_, i) => Text(dates.format(i.issuedAt)),
        ),
        RecordColumn(
          id: 'status',
          label: l.invoicingColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 2,
          sortKey: status,
          cell: (_, i) => Text(status(i)),
        ),
        RecordColumn(
          id: 'amount',
          label: l.financesColumnAmount,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 2,
          sortKey: (i) => i.totalCents,
          cell: (_, i) =>
              Text(format.moneyIn(i.currency).formatMinor(i.totalCents)),
        ),
        invoiceRemainingColumn(
          context,
          all: invoicesAsync.requireValue,
          matches: matches,
          forCustomer: true,
        ),
      ],
    );
  }
}
