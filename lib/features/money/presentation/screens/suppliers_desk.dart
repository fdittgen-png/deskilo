// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3615 (desk M2) — the suppliers at the desk: a records table (#3606) of
// number, name, what is still open per currency and the last purchase,
// with Active and Archived as chips; a supplier's payables open beside it
// at its address, `/money/suppliers/<id>` (#3607); edit, bank and archive
// are the row's actions, the same flows as the list on a phone.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show Supplier;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/from_file_page.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/from_file_button.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/money_tool_rights.dart';
import '../../domain/party_link.dart';
import '../../domain/purchase.dart';
import '../../domain/supplier_balance.dart';
import '../../domain/supplier_party_link.dart' show billingCustomersManagePermission;
import '../../domain/supplier_standing.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_balance_provider.dart';
import '../../providers/supplier_providers.dart';
import '../widgets/party_link_card.dart';
import '../widgets/purchase_payables.dart';
import '../widgets/recurring_cost_form.dart';
import '../widgets/supplier_party_member_card.dart';
import '../widgets/suppliers_sheet.dart';
import 'purchases_desk.dart';

/// The suppliers' address; a supplier is `/money/suppliers/<id>`.
const String suppliersPath = '/money/suppliers';

/// The suppliers table, with the open supplier's payables beside it.
class SuppliersDesk extends ConsumerWidget {
  const SuppliersDesk({
    super.key,
    required this.view,
    required this.held,
    required this.canOpen,
  });

  /// Whether the reader may open a supplier's payables (viewFinances or
  /// managePurchases): without, the rows open nothing.
  final bool canOpen;

  /// The suppliers list of the phone: its add, edit, bank and archive.
  final SuppliersView view;

  /// The wire names of the permissions the person holds.
  final Set<String> held;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OpenRecord(
    listPath: suppliersPath,
    builder: (context, id) => ListDetailScaffold(
      id: 'suppliers',
      paneStore: ref.watch(paneWidthStoreProvider),
      list: _table(context, ref),
      selected: recordBesideList(context) ? id : null,
      onClose: () => closeRecord(context, suppliersPath),
      onMove: (id) => moveToRecord(context, suppliersPath, id),
      detail: (context, id) => SupplierRecord(
        key: ValueKey('supplier-panel-$id'),
        workspaceId: view.workspaceId,
        supplierId: id,
        held: held,
        onClose: () => closeRecord(context, suppliersPath),
      ),
    ),
  );

  Widget _table(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final workspaceId = view.workspaceId;
    final read = ref.watch(suppliersProvider(workspaceId));
    final standings = supplierStandings(
      ref.watch(purchasesProvider(workspaceId)).value ?? // empty-ok: a failed read leaves the last purchase blank
          const <PurchaseSummary>[],
      year: ref.watch(clockProvider).now().year,
    );
    // What each supplier is still owed, per currency, as the server sums it over every open bill.
    final balances = ref.watch(supplierBalancesProvider(workspaceId)).settledRead;
    final open = <String, Map<String, int>>{};
    for (final b in balances.value ?? const <SupplierBalance>[]) { // empty-ok: the column says that it was not read
      (open[b.supplierId] ??= {})[b.currency] = b.remainingCents;
    }
    return RecordsTable<Supplier>(
      tableId: 'suppliers',
      rows: read.value ?? const <Supplier>[], // empty-ok: the table shows loading or failed while it is not read
      state: switch (read) {
        AsyncData() => RecordsState.ready,
        AsyncError() => RecordsState.failed,
        _ => RecordsState.loading,
      },
      error: read.error,
      onRetry: () => ref.invalidate(suppliersProvider(workspaceId)),
      keyOf: (s) => s.id,
      nameOf: (s) => s.name,
      searchText: (s) => '${s.number} ${s.name} ${s.taxIdEntered}',
      onOpen: (s) {
        if (canOpen) openRecord(context, suppliersPath, s.id);
      },
      empty: EmptyOrFromFile(FromFile.suppliers, says: Text(l.suppliersEmpty)),
      initialQuery: const RecordsQuery(chip: 'active', sortColumn: 'name'),
      chips: [
        RecordChip(
          id: 'active',
          label: l.servicesActive,
          keeps: (s) => s.isActive,
        ),
        RecordChip(
          id: 'archived',
          label: l.suppliersArchivedChip,
          keeps: (s) => !s.isActive,
        ),
      ],
      columns: [
        RecordColumn(
          id: 'number',
          label: l.suppliersFieldNumber,
          kind: RecordColumnKind.documentNumber,
          rank: 1,
          staysBeside: false,
          flex: 2,
          sortKey: (s) => DocumentNumber(s.number),
          cell: (_, s) => Text(s.number),
        ),
        RecordColumn(
          id: 'name',
          label: l.suppliersFieldName,
          flex: 4,
          hideable: false,
          sortKey: (s) => s.name,
          cell: (_, s) => Text(s.name, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'open',
          label: l.invoicingColOpen,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          // One line per currency, never one sum across them.
          cell: (_, s) => Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // what could not be read is said, never left blank like nothing owed
              // #4414 kept: one cell of a row; the banner would stand in every row
              if (canOpen && balances.hasError) Text(l.toPayNotRead),
              for (final e in (open[s.id] ?? const <String, int>{}).entries)
                if (e.value > 0)
                  Text(format.moneyIn(e.key).formatMinor(e.value)),
            ],
          ),
        ),
        RecordColumn(
          id: 'last',
          label: l.suppliersLastPurchase,
          kind: RecordColumnKind.date,
          rank: 2,
          staysBeside: false,
          flex: 2,
          sortKey: (s) => standings[s.id]?.lastBillOn ?? DateTime(0),
          cell: (_, s) => Text(switch (standings[s.id]?.lastBillOn) {
            final on? => format.dates(DateShape.date).format(on),
            null => '',
          }),
        ),
      ],
      rowActions: (s) => [
        RecordAction(
          id: 'edit',
          label: l.suppliersEdit,
          icon: Icons.edit_outlined,
          onRun: (s) => view.edit(context, ref, s),
        ),
        if (view.contactsOn(ref))
          RecordAction(
            id: 'contacts',
            label: l.suppliersContacts,
            icon: Icons.contacts_outlined,
            onRun: (s) => view.contacts(context, s),
          ),
        RecordAction(
          id: 'bank',
          label: l.suppliersBank,
          icon: Icons.account_balance_outlined,
          onRun: (s) => view.bank(context, ref, s),
        ),
        RecordAction(
          id: 'archive',
          label: s.isActive ? l.suppliersArchive : l.suppliersRestore,
          icon: s.isActive ? Icons.archive_outlined : Icons.unarchive_outlined,
          onRun: (s) => view.archive(context, ref, s),
        ),
      ],
      cardBuilder: (context, s) => ListTile(
        title: Text(s.name, overflow: TextOverflow.ellipsis),
        subtitle: Text(s.number),
      ),
    );
  }
}

/// A supplier at its address: what the space owes them, each document
/// opening at its own address.
class SupplierRecord extends ConsumerWidget {
  const SupplierRecord({
    super.key,
    required this.workspaceId,
    required this.supplierId,
    required this.held,
    this.onClose,
  });

  final String workspaceId;
  final String supplierId;

  /// The wire names of the permissions the person holds.
  final Set<String> held;

  /// Set when the supplier stands beside the table: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliers = ref.watch(suppliersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
    final supplier = suppliers?.where((s) => s.id == supplierId).firstOrNull;
    return Scaffold(
      appBar: switch (onClose) {
        final close? => recordPaneBar(context, title: supplier?.name ?? context.l10n.bookRoleSuppliers, onClose: close, closeKey: const ValueKey('supplier-close')),
        null => pageBar(context, title: supplier?.name ?? context.l10n.bookRoleSuppliers),
      },
      // A supplier the reader cannot read, or none of that id, is said in
      // words; nothing is shown as if it were theirs.
      body: suppliers != null && supplier == null
          ? Center(
              child: Text(
                context.l10n.searchRecordUnreadable,
                key: const ValueKey('search-record-unreadable'),
              ),
            )
          // The whole record is one scrolling page: the payables are a plain column that the purchases sheet scrolls
          // itself, and a short window has no room for a list of its own under the cards.
          : SingleChildScrollView(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // #3855 -- the member this supplier also is, linked as the same person
                if (supplier != null)
                  SupplierPartyMemberCard(
                    workspaceId: workspaceId,
                    supplier: supplier,
                    mayLink: held.contains(purchaseManagePermission) && held.contains(billingCustomersManagePermission),
                    mayReadCustomers: held.any(MoneyToolRights.billingCustomers.contains),
                  ),
                // #4690 -- the DesKilo business this supplier is, with that business's consent
                if (supplier != null && held.contains(purchaseManagePermission))
                  PartyLinkCard(workspaceId: workspaceId, kind: PartyLinkKind.supplier, subjectId: supplier.id,
                      subjectName: supplier.name, supplier: supplier),
                if (supplier != null)
                  RecurringCostStart(
                    keyName: 'supplier-recurring',
                    facts: () => (supplierId: supplier.id, title: supplier.name, amountCents: null, startsOn: null),
                  ),
                PurchasePayablesView(
                  workspaceId: workspaceId,
                  supplierId: supplierId,
                  canPay: held.contains(purchasePayPermission),
                  canOffset: held.contains(purchaseOffsetPermission),
                  onOpen: (id) async => openRecordFrom(context, '$purchaseDocPath/$id'),
                ),
              ],
              ),
            ),
    );
  }
}
