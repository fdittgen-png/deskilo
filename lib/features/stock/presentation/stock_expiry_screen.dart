// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4431 (G17) -- the expiry report: at a date the person chooses (today on the business's calendar by default), every lot or
// piece on hand that is expired at it or expires after it, by date then place, for one place and one item group if asked. The
// same rows print through the report engine with the layout the business edits. The server reads it (the stock's own read);
// a failure says so and reads again, and nothing is shown as an empty list that was not read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_expiry.dart';
import '../providers/stock_providers.dart';
import 'stock_place_text.dart';
import 'stock_read_failed.dart';

class StockExpiryScreen extends ConsumerStatefulWidget {
  const StockExpiryScreen({super.key});

  @override
  ConsumerState<StockExpiryScreen> createState() => _StockExpiryState();
}

class _StockExpiryState extends ConsumerState<StockExpiryScreen> {
  late final ValueNotifier<ExpiryQuery> _query = ValueNotifier(
    ExpiryQuery(on: ref.read(businessDateOfProvider)(ref.read(clockProvider).now())),
  );
  final _horizon = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    _horizon.dispose();
    super.dispose();
  }

  void _set({DateTime? on, ExpiryScope? scope, int? Function()? horizon, String? Function()? place, String? Function()? group}) {
    final q = _query.value;
    _query.value = ExpiryQuery(
      on: on ?? q.on,
      scope: scope ?? q.scope,
      horizonDays: horizon == null ? q.horizonDays : horizon(),
      locationId: place == null ? q.locationId : place(),
      groupId: group == null ? q.groupId : group(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    // #4795 slice 4 -- a Records page: the filters in the table's bar, the rows in a table at the desk and cards on a
    // phone, "Print" worded in the page's bar
    return ValueListenableBuilder<ExpiryQuery>(
      valueListenable: _query,
      builder: (context, query, _) {
        final provider = workspaceId == null ? null : stockExpiryReportProvider((workspaceId: workspaceId, query: query));
        final report = provider == null ? null : ref.watch(provider).value;
        final printer = ref.watch(stockExpiryPrinterProvider);
        return MasterListPage(
          title: l10n.stockExpiryTitle,
          create: printer != null && report != null && report.rows.isNotEmpty
              ? ListNew(
                  key: const ValueKey('stock-expiry-print'),
                  label: l10n.stockExpiryPrint,
                  onPressed: () => unawaited(printer.print(context, ref, report: report, query: query)),
                )
              : null,
          actions: [HelpDot(l10n.stockExpiryTitle, anchor: MoneyHelpAnchor.moneyStockExpiry)],
          table: workspaceId == null || provider == null
              ? const LoadingView()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Filters(workspaceId: workspaceId, query: query, horizon: _horizon, set: _set),
                    const FormGap(),
                    Expanded(
                      child: StockRead(
                        keyName: 'stock-expiry',
                        fills: true,
                        value: ref.watch(provider),
                        onRetry: () => ref.invalidate(provider),
                        isEmpty: (report) => report.rows.isEmpty,
                        empty: l10n.stockExpiryNone,
                        emptyIcon: Icons.event_available_outlined,
                        data: (report) => _Rows(report: report),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Filters extends ConsumerWidget {
  const _Filters({required this.workspaceId, required this.query, required this.horizon, required this.set});

  final String workspaceId;
  final ExpiryQuery query;
  final TextEditingController horizon;
  final void Function({DateTime? on, ExpiryScope? scope, int? Function()? horizon, String? Function()? place, String? Function()? group}) set;

  String _scopeText(AppLocalizations l10n, ExpiryScope s) => switch (s) {
    ExpiryScope.expired => l10n.stockExpiryScopeExpired,
    ExpiryScope.expiring => l10n.stockExpiryScopeExpiring,
    ExpiryScope.both => l10n.stockExpiryScopeBoth,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value ?? const []; // empty-ok: a place is a choice, not a need
    final groups = ref.watch(itemGroupListProvider(workspaceId)).value ?? const []; // empty-ok: a group is a choice, not a need
    // two filters to a line where a line holds fewer than two of their full width (a phone)
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth < 2 * kFilterFieldMaxWidth + AppSpacing.md ? (box.maxWidth - AppSpacing.md) / 2 : kFilterFieldMaxWidth;
        Widget field(Widget child) => SizedBox(width: width, child: child);
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            field(AppDateField(
              key: const ValueKey('stock-expiry-date'),
              label: l10n.stockExpiryDate,
              value: query.on,
              onChanged: (d) => set(on: d.date),
            )),
            field(AppDropdownField<ExpiryScope>(
              key: const ValueKey('stock-expiry-scope'),
              label: l10n.stockExpiryScope,
              value: query.scope,
              items: [for (final s in ExpiryScope.values) (s, _scopeText(l10n, s))],
              onChanged: (v) => set(scope: v),
            )),
            field(AppTextField(
              key: const ValueKey('stock-expiry-horizon'),
              controller: horizon,
              label: l10n.stockExpiryHorizon,
              helper: l10n.stockExpiryHorizonHint,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) => set(horizon: () => int.tryParse(v.trim())),
            )),
            field(AppDropdownField<String?>(
              key: const ValueKey('stock-expiry-place'),
              label: l10n.stockExpiryPlace,
              value: query.locationId,
              items: [(null, l10n.stockExpiryAny), for (final p in places) (p.id, p.code)],
              onChanged: (v) => set(place: () => v),
            )),
            if (groups.isNotEmpty)
              field(AppDropdownField<String?>(
                key: const ValueKey('stock-expiry-group'),
                label: l10n.stockExpiryGroup,
                value: query.groupId,
                items: [(null, l10n.stockExpiryAny), for (final g in groups) (g.id, g.name)],
                onChanged: (v) => set(group: () => v),
              )),
          ],
        );
      },
    );
  }
}

/// The rows of a read report that has rows, with the notice of a list that was cut.
class _Rows extends StatelessWidget {
  const _Rows({required this.report});

  final ExpiryReport report;

  String _days(AppLocalizations l10n, ExpiryRow row) => switch (row.days) {
    < 0 => l10n.stockExpiryDaysPast('${-row.days}'),
    0 => l10n.taskRecorderValueToday,
    _ => l10n.stockExpiryDaysAhead('${row.days}'),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    String item(ExpiryRow r) => [r.itemName, if (r.variantLabel.isNotEmpty) r.variantLabel].join(' · ');
    String lot(ExpiryRow r) => [if (r.lotCode.isNotEmpty) r.lotCode, if (r.tag.isNotEmpty) r.tag].join(' · ');
    String place(ExpiryRow r) => [r.locationCode, if (r.locationName.isNotEmpty) r.locationName].join(' · ');
    String quantity(ExpiryRow r) => stockQuantityShown(context, r.quantity, r.unit);
    Widget days(ExpiryRow r) => Text(_days(l10n, r), style: r.days < 0 ? error : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (report.cut)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(l10n.stockExpiryCut(report.rows.length), key: const ValueKey('stock-expiry-cut')),
          ),
        Expanded(
          child: RecordsTable<(int, ExpiryRow)>(
            tableId: 'stock-expiry',
            rows: [...report.rows.indexed],
            keyOf: (e) => '${e.$1}',
            searchText: (e) => '${item(e.$2)} ${lot(e.$2)} ${place(e.$2)}',
            onOpen: (_) {},
            empty: const SizedBox.shrink(),
            columns: [
              RecordColumn(
                id: 'item',
                label: l10n.acctMapKindItem,
                rank: 0,
                flex: 2,
                cell: (context, e) => Text(item(e.$2), key: ValueKey('stock-expiry-row-${e.$1}')),
                sortKey: (e) => item(e.$2),
              ),
              RecordColumn(id: 'lot', label: l10n.stockColLot, kind: RecordColumnKind.documentNumber, rank: 1, flex: 2, cell: (context, e) => Text(lot(e.$2))),
              RecordColumn(id: 'place', label: l10n.stockExpiryPlace, rank: 2, flex: 2, cell: (context, e) => Text(place(e.$2)), sortKey: (e) => place(e.$2), sortsAsWritten: true),
              RecordColumn(id: 'quantity', label: l10n.standaloneInvoiceLineQuantity, kind: RecordColumnKind.number, rank: 0, cell: (context, e) => Text(quantity(e.$2))),
              RecordColumn(id: 'expires', label: l10n.stockColExpires, kind: RecordColumnKind.date, rank: 0, cell: (context, e) => days(e.$2), sortKey: (e) => e.$2.days),
            ],
            cardBuilder: (context, e) => ListTile(
              key: ValueKey('stock-expiry-row-${e.$1}'),
              title: Text(item(e.$2)),
              subtitle: Text([lot(e.$2), place(e.$2), quantity(e.$2)].where((t) => t.isNotEmpty).join(' · ')),
              trailing: days(e.$2),
            ),
          ),
        ),
      ],
    );
  }
}
