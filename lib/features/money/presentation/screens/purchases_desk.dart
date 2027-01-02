// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3615 (desk M2) — the purchases at the desk: a records table (#3606) of
// date, supplier, category, document number, net, VAT, gross, what is
// still open and a mark when a receipt is filed; the chips Open, This month
// and Without receipt with their counts; the footer adds the gross per
// currency, never across. A row opens its document beside the table at its
// address, `/money/purchases/doc/<id>` (#3607). N records a purchase: the
// same "Add a purchase" as on a phone, its supplier bill a side panel
// (#3608). The other doors of the purchases page stand above the table. A bill
// whose VAT is missing is marked by its supplier, and its row's action states it.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../providers/credit_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import '../widgets/purchase_bill_state.dart';
import '../widgets/purchase_category_filter.dart';
import '../widgets/purchase_labels.dart';
import '../widgets/purchase_tax_button.dart';
import '../widgets/purchases_sheet.dart';

/// The purchases list's address; a document opens under [purchaseDocPath].
const String _purchasesPath = '/money/purchases';

/// Where a document opens: `/money/purchases/doc/<id>`.
const String purchaseDocPath = '/money/purchases/doc';

/// One row: the document, its supplier's name (empty when it has none or the
/// name is not known), what is still open of it (null before its approval and
/// while the payables are not read) and where it stands.
typedef _Row = ({PurchaseSummary doc, String supplier, int? open, BillState state});

/// What [doc] is filed under: its category, or what it is for where it names none.
String _categoryText(AppLocalizations l, PurchaseSummary doc) => switch (doc.purpose) {
  final purpose? when doc.category.isEmpty => purchasePurposeLabel(l, purpose),
  _ => doc.category,
};

/// Where the document of [r] stands, in the words of its page.
Widget _stateMark(AppLocalizations l, _Row r) =>
    billStateMark(kind: r.state.kind, text: billStateWord(l, r.state, doc: r.doc), maxLines: 1);

/// The same in a row of the table, in one short word: what took the place of a withdrawn bill is said on its page.
Widget _stateCell(AppLocalizations l, _Row r) => r.state.kind == BillStateKind.withdrawn
    ? billStateMark(kind: r.state.kind, text: l.billStateWithdrawnShort, maxLines: 1)
    : _stateMark(l, r);

/// How the suppliers' list was read, which says why a name may be missing
/// (#4067).
enum _SuppliersRead { loading, read, failed }

/// The supplier of a row: its name, or one muted line that says why there is
/// none; never a blank.
Widget _supplierText(
  BuildContext context,
  AppLocalizations l,
  _Row r,
  _SuppliersRead read,
) {
  final String? line = r.supplier.isNotEmpty
      ? null
      : r.doc.supplierId == null
      ? l.scheduleNoSupplier
      : switch (read) {
          _SuppliersRead.loading => '',
          _SuppliersRead.read || _SuppliersRead.failed =>
            l.purchasesSupplierNotRead,
        };
  final theme = Theme.of(context);
  return Text(
    line ?? r.supplier,
    overflow: TextOverflow.ellipsis,
    style: line == null || line.isEmpty
        ? null
        : TextStyle(color: theme.colorScheme.onSurfaceVariant),
  );
}

/// The purchases table, with the open document beside it.
class PurchasesDesk extends ConsumerStatefulWidget {
  const PurchasesDesk({
    super.key,
    required this.workspaceId,
    required this.held,
    required this.doors,
  });

  final String workspaceId;

  /// The wire names of the permissions the person holds.
  final Set<String> held;

  /// The purchases page's other doors (suppliers, lease, equipment…).
  final List<Widget> doors;

  @override
  ConsumerState<PurchasesDesk> createState() => _PurchasesDeskState();
}

/// The table's state: the expense category it is narrowed to.
class _PurchasesDeskState extends ConsumerState<PurchasesDesk> {
  /// The category the person narrowed the table to; null for every purchase.
  String? _category;

  String get workspaceId => widget.workspaceId;

  @override
  Widget build(BuildContext context) => OpenRecord(
    listPath: purchaseDocPath,
    builder: (context, id) => ListDetailScaffold(
      id: 'purchases',
      paneStore: ref.watch(paneWidthStoreProvider),
      list: _list(context),
      selected: recordBesideList(context) ? id : null,
      onClose: () => context.go(_purchasesPath),
      onMove: (id) => moveToRecord(context, purchaseDocPath, id),
      detail: (context, id) => PurchaseRecord(
        key: ValueKey('purchase-panel-$id'),
        workspaceId: workspaceId,
        purchaseId: id,
        held: widget.held,
        onClose: () => context.go(_purchasesPath),
      ),
    ),
  );

  Widget _list(BuildContext context) {
    final purchases = ref.watch(purchasesProvider(workspaceId));
    // What is open is read from the payables, for who may read them; a
    // payables read that fails leaves the column empty, never at zero.
    final payables = ref
        .watch(payablesProvider(workspaceId))
        .value; // empty-ok: an unread payable leaves the open column empty
    final supplierRead = ref.watch(suppliersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final suppliers = {
      for (final s
          in supplierRead.value ?? // empty-ok: an unread supplier is said as "not read" on its row
              const <Supplier>[])
        s.id: s.name,
    };
    final claims = <String, List<PurchaseObligation>>{};
    for (final p in payables ?? const <PayableRow>[]) {
      claims.putIfAbsent(p.obligation.purchaseId, () => []).add(p.obligation);
    }
    // nothing is open before the approval, whatever the document lists
    int? open(PurchaseSummary d) => payables == null || d.state != PurchaseState.approved
        ? null
        : (claims[d.id] ?? const []).fold<int>(0, (sum, o) => sum + o.remainingCents);
    final category = purchaseCategoryShown(ref, workspaceId, _category);
    final rows = <_Row>[
      for (final d in purchasesInCategory(purchases.value ?? const <PurchaseSummary>[], category)) // empty-ok: the table shows loading or failed while it is not read
        (
          doc: d,
          supplier: suppliers[d.supplierId] ?? '',
          open: open(d),
          state: billStateOf(d, claims[d.id]),
        ),
    ];
    return _PurchasesTable(
      workspaceId: workspaceId,
      above: _above(),
      asksVat: ref.watch(businessChargesVatProvider),
      mayStateVat: ref.watch(purchaseApprovalAccessProvider(workspaceId)),
      rows: rows,
      suppliersRead: switch (supplierRead) {
        AsyncData() => _SuppliersRead.read,
        AsyncError() => _SuppliersRead.failed, // #4414 kept: a column's state
        _ => _SuppliersRead.loading,
      },
      state: switch (purchases) {
        AsyncData() => RecordsState.ready,
        AsyncError() => RecordsState.failed,
        _ => RecordsState.loading,
      },
      error: purchases.error,
      onRetry: () => ref.invalidate(purchasesProvider(workspaceId)),
      today: ref
          .watch(invoicingBusinessProvider)
          .dayOf(ref.watch(clockProvider).now()),
      onOpen: (id) => openRecord(context, purchaseDocPath, id),
    );
  }

  /// The other doors of the purchases page and the choice of a category; they scroll away with the rows.
  Widget _above() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.doors.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.md,
            top: AppSpacing.md,
            right: AppSpacing.md,
          ),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: widget.doors,
          ),
        ),
      // The table's own filters are chips of one choice; a category is chosen beside them, so both apply.
      PurchaseCategoryFilter(
        workspaceId: workspaceId,
        value: _category,
        // recorder-key-exempt: a data callback; the filter's dropdown is keyed.
        onChanged: (c) => setState(() => _category = c),
        padding: const EdgeInsets.only(left: AppSpacing.md, top: AppSpacing.md, right: AppSpacing.md),
      ),
    ],
  );
}

class _PurchasesTable extends StatelessWidget {
  const _PurchasesTable({
    required this.workspaceId,
    required this.above,
    required this.asksVat,
    required this.mayStateVat,
    required this.rows,
    required this.suppliersRead,
    required this.state,
    this.error,
    required this.onRetry,
    required this.today,
    required this.onOpen,
  });

  final String workspaceId;

  /// What stands above the records and scrolls away with them.
  final Widget above;

  /// Whether the business charges VAT, so that the table has the net and the VAT of a bill and marks one without it.
  final bool asksVat;

  /// Whether the person may state the VAT of an approved bill.
  final bool mayStateVat;
  final List<_Row> rows;
  final _SuppliersRead suppliersRead;
  final RecordsState state;

  /// #4097 — why the read failed, for the table to tell a refusal.
  final Object? error;
  final VoidCallback onRetry;

  /// The business's day: what "this month" is.
  final DateTime today;
  final ValueChanged<String> onOpen;

  /// Whether the VAT of [r] is missing and this business asks for it.
  bool _vatMissing(_Row r) => asksVat && r.doc.taxMissing;

  /// The [supplier] of [r], with the mark of a missing VAT after it.
  Widget _marked(AppLocalizations l, _Row r, Widget supplier) => !_vatMissing(r)
      ? supplier
      : Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            Flexible(child: supplier),
            purchaseVatMissingMark(
              l,
              key: ValueKey('purchase-vat-missing-${r.doc.id}'),
              approved: r.doc.state == PurchaseState.approved,
            ),
          ],
        );

  /// The filters above the table: what is open, this month's, and what has no receipt.
  List<RecordChip<_Row>> _chips(AppLocalizations l) => [
    RecordChip(
      id: 'open',
      label: l.invoicingFilterOpen,
      keeps: (r) => (r.open ?? 0) > 0,
    ),
    RecordChip(
      id: 'month',
      label: l.overviewThisMonth,
      keeps: (r) =>
          r.doc.dated != null &&
          r.doc.dated!.year == today.year &&
          r.doc.dated!.month == today.month,
    ),
    RecordChip(
      id: 'no-receipt',
      label: l.purchasesWithoutReceipt,
      keeps: (r) => r.doc.receipts == 0,
    ),
  ];

  /// The card of [r] on a phone: its supplier, what it is filed under, where it stands and its [amount].
  Widget _card(BuildContext context, _Row r, String amount) {
    final l = context.l10n;
    return ListTile(
      title: _supplierText(context, l, r, suppliersRead),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_categoryText(l, r.doc) case final said when said.isNotEmpty) Text(said),
          WholeOnCard(child: _stateMark(l, r)),
        ],
      ),
      trailing: RecordCardEnd(children: [Text(amount)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    String figure(_Row r, int? minor) =>
        minor == null ? '' : format.moneyIn(r.doc.currency).formatMinor(minor);
    return RecordsTable<_Row>(
      tableId: 'purchases',
      above: above,
      rows: rows,
      state: state,
      error: error,
      onRetry: onRetry,
      keyOf: (r) => r.doc.id,
      searchText: (r) => '${r.supplier} ${_categoryText(l, r.doc)} ${r.doc.reference}',
      onOpen: (r) => onOpen(r.doc.id),
      nameOf: (r) => r.doc.reference.isEmpty ? r.supplier : r.doc.reference,
      rowActions: (r) => [
        if (mayStateVat && _vatMissing(r) && r.doc.state == PurchaseState.approved)
          RecordAction(
            id: 'state-vat',
            label: l.purchaseTaxState,
            icon: Icons.rule_outlined,
            onRun: (r) => showPurchaseTaxSheet(context, workspaceId: workspaceId, purchaseId: r.doc.id),
          ),
      ],
      empty: Center(child: Text(l.purchasesEmpty)),
      initialQuery: const RecordsQuery(sortColumn: 'date', ascending: false),
      chips: _chips(l),
      amountOf: (r) => (currency: r.doc.currency, minor: r.doc.grossCents),
      formatAmount: (c, m) => format.moneyIn(c).formatMinor(m),
      columns: [
        RecordColumn(
          id: 'date',
          label: l.numberSequenceDatePart,
          kind: RecordColumnKind.date,
          rank: 3,
          flex: 3,
          sortKey: (r) => r.doc.dated ?? DateTime(0),
          cell: (_, r) =>
              Text(r.doc.dated == null ? '' : dates.format(r.doc.dated!)),
        ),
        RecordColumn(
          id: 'supplier',
          label: l.purchasesSupplier,
          flex: 4,
          hideable: false,
          sortKey: (r) => r.supplier,
          // the one column that is always there, in a narrow window and beside an open bill too, so the mark never goes with it
          cell: (context, r) => _marked(l, r, _supplierText(context, l, r, suppliersRead)),
        ),
        RecordColumn(
          id: 'category',
          label: l.servicesCategory,
          rank: 4,
          staysBeside: false,
          flex: 3,
          sortKey: (r) => _categoryText(l, r.doc),
          cell: (_, r) => Text(_categoryText(l, r.doc), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l.billStateColumn,
          kind: RecordColumnKind.state,
          rank: 0,
          staysBeside: false,
          flex: 4,
          sortKey: (r) => billStateWord(l, r.state, doc: r.doc),
          cell: (_, r) => _stateCell(l, r),
        ),
        RecordColumn(
          id: 'number',
          label: l.invoiceRegisterNumber,
          kind: RecordColumnKind.documentNumber,
          rank: 0,
          staysBeside: false,
          flex: 3,
          cell: (_, r) => Text(
            r.doc.reference.isEmpty || r.doc.withdraws
                ? purchaseDocumentLabel(l, r.doc)
                : r.doc.reference,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        // The first to go: the gross says the amount, and is all there is where the business charges no VAT.
        if (asksVat) RecordColumn(
          id: 'net',
          label: l.purchaseOrderSummaryNet,
          kind: RecordColumnKind.number,
          rank: 6,
          staysBeside: false,
          flex: 3,
          cell: (_, r) => Text(figure(r, r.doc.netCents)),
        ),
        if (asksVat) RecordColumn(
          id: 'vat',
          label: l.vatTitle,
          kind: RecordColumnKind.number,
          rank: 7,
          staysBeside: false,
          flex: 3,
          cell: (_, r) => Text(figure(r, r.doc.taxCents)),
        ),
        RecordColumn(
          id: 'gross',
          label: l.purchasesTotal,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: (r) => r.doc.grossCents,
          cell: (_, r) => Text(figure(r, r.doc.grossCents)),
        ),
        RecordColumn(
          id: 'open',
          label: l.invoicingColOpen,
          kind: RecordColumnKind.number,
          rank: 2,
          flex: 3,
          sortKey: (r) => r.open ?? -1,
          cell: (_, r) => Text(figure(r, r.open)),
        ),
        RecordColumn(
          id: 'receipt',
          label: l.purchasesReceiptColumn,
          rank: 5,
          staysBeside: false,
          flex: 3,
          cell: (_, r) => r.doc.receipts == 0
              ? const SizedBox.shrink()
              : Icon(
                  Icons.attach_file,
                  size: 18,
                  semanticLabel: l.purchasesReceiptColumn,
                ),
        ),
      ],
      cardBuilder: (context, r) => _card(context, r, figure(r, r.doc.grossCents)),
      cardAction: (_, r) => r.doc.taxMissing
          ? PurchaseTaxButton(workspaceId: workspaceId, purchaseId: r.doc.id, approved: r.doc.state == PurchaseState.approved)
          : const SizedBox.shrink(),
    );
  }
}
