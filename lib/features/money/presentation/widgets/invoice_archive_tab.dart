// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/customer_name_text.dart';
import '../../../../core/parties/joined_records.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart';
import '../invoice_status.dart';
import '../period_label.dart';
import 'invoice_detail_sheet.dart';
import 'invoice_journey_view.dart';
import 'open_invoice_card.dart';

/// Archive sort orders (field request: sort and filter by member and
/// period).
enum _InvoiceSort { newest, member, period }

/// The invoice ARCHIVE (0060): every member sees their own invoices, admins
/// the workspace's. For issuers the archive holds CLOSED invoices only
/// (paid or erroneous) — what is still open lives on the Open tab.
///
/// A row is a summary, not a control panel: number, status, month, amount.
/// Reading the document and acting on it happen in the detail sheet one tap
/// away — the archive used to offer three cramped icon buttons and no way to
/// see what an invoice actually contained.
class InvoiceArchiveTab extends ConsumerStatefulWidget {
  const InvoiceArchiveTab({
    super.key,
    required this.canIssue,
    required this.showMemberNames,
    required this.countryCode,
    required this.isEu,
    this.openOnly = false,
  });

  /// Whether the list begins with the invoices still to be paid, as a link to them asks; the chip above it shows all.
  final bool openOnly;

  /// Whether the viewer may issue/correct (owner, or admin with the
  /// adminInvoicing delegation) — also what splits the hub's archive from a
  /// member's plain one.
  final bool canIssue;

  /// Admins see whose invoice a row is; members do not need to be told.
  final bool showMemberNames;

  final String countryCode;

  /// 2014/55/EU: the e-invoice affordance shows for EU workspaces.
  final bool isEu;

  @override
  ConsumerState<InvoiceArchiveTab> createState() => _InvoiceArchiveTabState();
}

class _InvoiceArchiveTabState extends ConsumerState<InvoiceArchiveTab> {
  String? _filterMemberId;
  String? _filterPeriod;
  _InvoiceSort _sort = _InvoiceSort.newest;

  /// Cancelled (voided) invoices are hidden BY DEFAULT (#452, field
  /// request) — the chip lets issuers pull the correction trail back in.
  bool _hideVoided = true;

  /// Only the invoices still to be paid.
  late bool _openOnly = widget.openOnly;

  bool get _filtering => _openOnly || _filterMemberId != null || _filterPeriod != null;

  @override
  void didUpdateWidget(InvoiceArchiveTab old) {
    super.didUpdateWidget(old);
    if (widget.openOnly != old.openOnly) _openOnly = widget.openOnly;
  }

  void _clearFilters() => setState(() {
        _filterMemberId = null;
        _filterPeriod = null;
        _openOnly = false;
      });

  /// Opens the detail sheet and runs whatever it decided on.
  Future<void> _open(
    Invoice invoice, {
    required InvoiceMatch? match,
    required ({int count, DateTime last})? reminder,
    required String replacedByNumber,
  }) async {
    await showInvoiceDetailSheet(
      context,
      ref: ref,
      view: InvoiceDetailView(
        invoice: invoice,
        match: match,
        settledByNumber: settledByNumberOf(
            invoice, ref.read(shownInvoicesProvider).requireValue),
        canIssue: widget.canIssue,
        isEu: widget.isEu,
        reminder: reminder,
        replacedByNumber: replacedByNumber,
        showMemberName: widget.showMemberNames,
        transmission: ref.read(invoiceTransmissionsProvider).value?[invoice.id],
        journey: readInvoiceJourney(
          ref,
          invoice,
          match: match,
          reminder: reminder,
          replacedByNumber: replacedByNumber,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final invoicesAsync = ref.watch(shownInvoicesProvider);
    return switch (invoicesAsync) {
      // #3680 — a row's status reads the matches and reminders: listed
      // only when they answered.
      AsyncData(value: final invoices) =>
        readsStandIn(ref, [invoiceMatchesProvider, invoiceRemindersProvider]) ??
            _body(context, l10n, invoices),
      AsyncError(:final error) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(invoicesProvider),
        ),
      _ => const LoadingView(),
    };
  }

  /// Whether [invoice] in [status] belongs to this list and passes what is chosen above it; [joined] names the customer
  /// of a joined record.
  bool _passes(Invoice invoice, InvoiceLifecycle status, JoinedRecords joined) =>
      (widget.canIssue ? _isClosed(status) && !(_hideVoided && invoice.isVoided) : !invoice.isVoided) &&
      (!_openOnly || (invoice.totalCents > 0 && !_isClosed(status))) &&
      (_filterMemberId == null || joined.keptOf(invoice.memberId) == _filterMemberId) &&
      (_filterPeriod == null || countedMonthOf(invoice) == _filterPeriod);

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    List<Invoice> invoices,
  ) {
    if (invoices.isEmpty) {
      return EmptyState(
        icon: Icons.receipt_long_outlined,
        title: l10n.invoicesEmpty,
      );
    }
    final matches = ref.watch(invoiceMatchesProvider).requireValue;
    final reminders = ref.watch(invoiceRemindersProvider).requireValue;
    InvoiceLifecycle statusOf(Invoice invoice) =>
        invoiceLifecycleOf(invoice, matches[invoice.id], all: invoices, matches: matches);

    // A correction chain, never a fork (0061): who replaced whom.
    final replacedBy = <String, String>{
      for (final invoice in invoices)
        if (invoice.replacesInvoiceId != null)
          invoice.replacesInvoiceId!: invoice.number,
    };
    // Filter options come from the ARCHIVE itself: member names are the
    // invoices' snapshots (departed members keep working), periods the
    // months they count in: a standalone invoice stands in the month it was issued.
    // Two joined records are one customer to filter by, under the name of the one that stays.
    final joined = ref.watch(joinedRecordsProvider).settled ?? JoinedRecords.none; // empty-ok: each record is one to filter by until it answers
    final memberOptions = _customersOf(invoices, joined);
    final periodOptions = {
      for (final invoice in invoices) countedMonthOf(invoice),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    // 0067 — in the hub the archive holds only CLOSED invoices: paid
    // (validated) or erroneous; open ones live on the Open tab. Members
    // (no tabs) see all of their invoices here.
    // A member's list holds the documents that concern THEM: issued, and
    // not tagged erroneous — a cancelled invoice owes nobody anything and
    // only confuses (field decision 0072). Issuers keep seeing everything
    // closed, erroneous included, because correcting is their job.
    // #452: cancelled invoices are filtered out by default for
    // EVERYONE; the chip (issuers only — a member's cancelled invoice
    // stays hidden, field decision 0072) shows them again on demand.
    // #831 — a regrouped source is reached from its settlement.
    final fold = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.settlementFold);
    final visible = [
      for (final invoice in invoices)
        if (!(fold && invoice.isFolded) && _passes(invoice, statusOf(invoice), joined)) invoice,
    ]..sort((a, b) => switch (_sort) {
        _InvoiceSort.newest => b.issuedAt.compareTo(a.issuedAt),
        _InvoiceSort.member => compareNames(a.memberName, b.memberName) != 0
            ? compareNames(a.memberName, b.memberName)
            : b.issuedAt.compareTo(a.issuedAt),
        _InvoiceSort.period =>
          countedMonthOf(b).compareTo(countedMonthOf(a)) != 0
              ? countedMonthOf(b).compareTo(countedMonthOf(a))
              : b.issuedAt.compareTo(a.issuedAt),
      });

    return _ArchiveLayout(
      filters: _filterBar(context, l10n, memberOptions, periodOptions, visible.length),
      child: visible.isEmpty
            ? EmptyState(
                icon: _filtering
                    ? Icons.filter_alt_off_outlined
                    : Icons.receipt_long_outlined,
                // A filtered-empty list is not an empty archive — saying
                // "no invoices yet" there sent people looking for a bug.
                title: _filtering
                    ? (l10n.invoiceFilterNoMatch)
                    : (l10n.invoicesEmpty),
              )
            : ListView.builder(
                padding: AppSpacing.mdAll,
                itemCount: visible.length,
                itemBuilder: (context, index) {
                  final invoice = visible[index];
                  final row = _row(
                    context,
                    l10n,
                    invoice,
                    standing: (match: matches[invoice.id], status: statusOf(invoice)),
                    reminder: reminders[invoice.id],
                    replacedByNumber: replacedBy[invoice.id] ?? '',
                  );
                  // #837 — the archive keeps the regrouping invoice AND
                  // the invoices behind it: they are the documentation
                  // of what was owed, reachable only from here.
                  if (!fold || invoice.settles.isEmpty) return row;
                  final all =
                      ref.read(shownInvoicesProvider).requireValue;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      row,
                      for (final source in invoice.settles)
                        FoldedSourceRow(
                          key: ValueKey('archive-folded-${source.invoiceId}'),
                          keyPrefix: 'archive-folded',
                          source: source,
                          settlement: invoice,
                          full: all
                              .where((i) => i.id == source.invoiceId)
                              .firstOrNull,
                          currency: appFormatOf(context).moneyIn(invoice.currency),
                        ),
                    ],
                  );
                },
              ),
    );
  }

  Widget _filterBar(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, String> memberOptions,
    List<String> periodOptions,
    int shown,
  ) =>
      Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.lg,
          top: AppSpacing.sm,
          right: AppSpacing.sm,
        ),
        child: Column(children: [
          Row(children: [
            if (widget.showMemberNames) ...[
              Expanded(
                child: AppDropdownField<String?>(
                  key: const ValueKey('invoice-filter-member'),
                  label: l10n.invoiceMemberLabel,
                  value: _filterMemberId,
                  items: [
                    (null, l10n.invoiceFilterAllMembers),
                    for (final entry in memberOptions.entries) (entry.key, customerNameText(l10n, entry.value)),
                  ],
                  onChanged: (value) => setState(() => _filterMemberId = value),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: AppDropdownField<String?>(
                key: const ValueKey('invoice-filter-period'),
                label: l10n.reserveMonthView,
                value: _filterPeriod,
                items: [
                  (null, l10n.invoiceFilterAllMonths),
                  for (final period in periodOptions) (period, monthLabel(context, period)),
                ],
                onChanged: (value) => setState(() => _filterPeriod = value),
              ),
            ),
            // #4795 -- a short choice is a menu anchored to its control, the chosen order checked
            MenuAnchor(
              menuChildren: [
                for (final (sort, key, label) in [
                  (_InvoiceSort.newest, 'invoice-sort-newest', l10n.invoiceSortNewest),
                  if (widget.showMemberNames) (_InvoiceSort.member, 'invoice-sort-member', l10n.invoiceSortByMember),
                  (_InvoiceSort.period, 'invoice-sort-period', l10n.invoiceSortByMonth),
                ])
                  MenuItemButton(
                    key: ValueKey(key),
                    leadingIcon: Icon(sort == _sort ? Icons.check : null),
                    onPressed: () => setState(() => _sort = sort),
                    child: Text(label),
                  ),
              ],
              builder: (context, menu, _) => IconButton(
                key: const ValueKey('invoice-sort'),
                tooltip: l10n.meSortTooltip,
                icon: const Icon(Icons.sort),
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              ),
            ),
          ]),
          // How much of the archive is on screen, and one tap back to all
          // of it. Issuers can pull the cancelled correction trail back
          // in (#452 — hidden by default).
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
            if (widget.canIssue)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: FilterChip(
                  key: const ValueKey('invoice-filter-hide-voided'),
                  label: Text(
                    l10n.invoiceShowCancelled,
                  ),
                  selected: !_hideVoided,
                  onSelected: (show) =>
                      setState(() => _hideVoided = !show),
                ),
              )
            else
              FilterChip(
                key: const ValueKey('invoice-filter-open'),
                label: Text(l10n.invoicingFilterOpen),
                selected: _openOnly,
                onSelected: (open) => setState(() => _openOnly = open),
              ),
            Text(
              l10n.invoiceCountShown(shown),
              key: const ValueKey('invoice-count'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            if (_filtering)
              TextButton(
                key: const ValueKey('invoice-filter-clear'),
                onPressed: _clearFilters,
                child: Text(l10n.invoiceFilterClear),
              ),
          ]),
        ]),
      );

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    Invoice invoice, {
    required ({InvoiceMatch? match, InvoiceLifecycle status}) standing,
    required ({int count, DateTime last})? reminder,
    required String replacedByNumber,
  }) {
    final (:match, :status) = standing;
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    final currency = appFormatOf(context).moneyIn(invoice.currency);
    return Card(
      child: ListTile(
        key: ValueKey('invoice-${invoice.id}'),
        onTap: () => _open(
          invoice,
          match: match,
          reminder: reminder,
          replacedByNumber: replacedByNumber,
        ),
        // 0068 field report: the number must stay READABLE — wrap instead
        // of ellipsizing.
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
        subtitle: Text([
          invoicePeriodLabel(context, invoice),
          if (widget.showMemberNames && invoice.clientName.isNotEmpty)
            invoice.clientName,
          dateFormat.format(invoice.issuedAt),
          if (widget.showMemberNames && reminder != null)
            l10n.invoiceRemindedBadge(reminder.count),
        ].join(' · ')),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            currency.formatMinor(invoice.totalCents),
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          // The one action frequent enough to stay on the row.
          IconButton(
            key: ValueKey('invoice-download-row-${invoice.id}'),
            tooltip: l10n.invoiceDownload,
            icon: const Icon(Icons.download_outlined),
            onPressed: () => downloadInvoicePdf(context, ref, invoice),
          ),
        ]),
      ),
    );
  }
}

/// Whether a document in [status] is done with. A partial payment is not: the
/// remainder is owed until its validated write-off (remainderCancelled).
bool _isClosed(InvoiceLifecycle status) => switch (status) {
  InvoiceLifecycle.paid ||
  InvoiceLifecycle.settledWithCredit ||
  InvoiceLifecycle.credited ||
  InvoiceLifecycle.takenOffInvoice ||
  InvoiceLifecycle.remainderCancelled ||
  InvoiceLifecycle.refunded ||
  InvoiceLifecycle.erroneous => true,
  _ => false,
};

/// Gives filters a bounded scroll area so the results remain reachable.
class _ArchiveLayout extends StatelessWidget {
  const _ArchiveLayout({required this.filters, required this.child});
  final Widget filters;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: constraints.maxHeight * .45),
        child: SingleChildScrollView(
          key: const ValueKey('invoice-archive-filters-scroll'),
          child: filters,
        ),
      ),
      Expanded(child: child),
    ]),
  );
}

/// The customers [invoices] can be filtered by, each once, under the name on a document of the record that stays of
/// [joined] ones; where it has none, under the name of the joined one.
Map<String, String> _customersOf(List<Invoice> invoices, JoinedRecords joined) => {
  for (final i in invoices.reversed) joined.keptOf(i.memberId): i.memberName,
  for (final i in invoices.reversed)
    if (!joined.isJoined(i.memberId)) i.memberId: i.memberName,
};
