// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4170 (B) -- Transfers: the goods that are on their way between two sites,
// what each load still holds, and the actions that move goods: moving them
// (at once inside a site, loaded onto the way between sites), receiving what
// arrived (all or in part, onto a place of the destination site) and taking
// goods out for use or as a loss. What is not received stays on the way and
// stays visible. The server decides who may; this screen asks the same.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/page_more_menu.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_config.dart';
import '../domain/stock_operations.dart';
import '../domain/stock_sites.dart';
import '../providers/stock_providers.dart';
import 'stock_config_text.dart';
import 'stock_day.dart';
import 'stock_move_sheets.dart';
import 'stock_place_text.dart';
import 'stock_quantity_field.dart';
import 'stock_read_failed.dart';
import 'stock_sheet_opener.dart';

class StockTransfersScreen extends ConsumerWidget {
  const StockTransfersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayManage = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
    final takeOutOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockTakeOut);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    // #4795 slice 4 -- a Records page: the loads on their way in a table at the desk, cards on a phone; "Move goods"
    // worded in the bar, taking goods out under More
    return MasterListPage(
      title: l10n.stockTransfersTitle,
      intro: l10n.stockTransfersOnTheWay,
      create: mayManage
          ? ListNew(
              key: const ValueKey('stock-move-open'),
              label: l10n.stockMoveOpen,
              onPressed: workspaceId == null ? null : () => _move(context, ref, workspaceId, takeOut: false),
            )
          : null,
      actions: [
        if (mayManage && takeOutOn && workspaceId != null)
          PageMoreMenu(
            key: const ValueKey('stock-transfers-more'),
            entries: [
              PageMoreEntry(
                key: const ValueKey('stock-takeout-open'),
                label: l10n.stockTakeOutOpen,
                onSelected: () => _move(context, ref, workspaceId, takeOut: true),
              ),
            ],
          ),
        if (workspaceId != null)
          StockReload(key: const ValueKey('stock-transfers-reload'), reads: [openTransfersProvider(workspaceId)]),
      ],
      table: workspaceId == null ? const LoadingView() : _OnTheWay(workspaceId: workspaceId, mayManage: mayManage),
    );
  }

  Future<void> _move(BuildContext context, WidgetRef ref, String workspaceId, {required bool takeOut}) => StockSheetOpener(ref).open(
    context,
    workspaceId,
    what: 'move',
    sheet: (choices) => showStockMoveSheet(
      context,
      ref.read(stockOperationsProvider),
      workspaceId: workspaceId,
      items: choices.items,
      places: choices.places,
      takeOut: takeOut,
    ),
    reads: [openTransfersProvider(workspaceId), ...stockLedgerReads],
  );
}

class _OnTheWay extends ConsumerWidget {
  const _OnTheWay({required this.workspaceId, required this.mayManage});

  final String workspaceId;
  final bool mayManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final transfers = ref.watch(openTransfersProvider(workspaceId));
    final addresses = ref.watch(stockAddressesProvider(workspaceId));
    final dates = appFormatOf(context).dates(DateShape.date);
    String route(StockTransfer t) => l10n.stockTransferRoute(addresses[t.fromLocationId] ?? t.fromCode, addresses[t.toLocationId] ?? t.toCode);
    Future<void> receive(StockTransfer t) => _receive(context, ref, workspaceId, t);
    return StockRead<List<StockTransfer>>(
      keyName: 'stock-transfers',
      fills: true,
      value: transfers,
      onRetry: () => ref.invalidate(openTransfersProvider(workspaceId)),
      isEmpty: (list) => list.isEmpty,
      empty: l10n.stockTransfersEmpty,
      emptyIcon: Icons.local_shipping_outlined,
      data: (list) => RecordsTable<StockTransfer>(
        tableId: 'stock-transfers',
        rows: list,
        keyOf: (t) => t.id,
        searchText: (t) => [route(t), for (final l in t.lines) l.itemName].join(' '),
        onOpen: (t) {
          if (mayManage) unawaited(receive(t));
        },
        empty: const SizedBox.shrink(),
        columns: [
          RecordColumn(
            id: 'route',
            label: l10n.stockColRoute,
            flex: 2,
            cell: (context, t) => Text(route(t), key: ValueKey('stock-transfer-${t.id}')),
            sortKey: route,
            sortsAsWritten: true,
          ),
          RecordColumn(
            id: 'loaded',
            label: l10n.stockColLoaded,
            kind: RecordColumnKind.date,
            rank: 1,
            cell: (context, t) => Text(dates.format(stockDayOf(ref, t.loadedAt))),
            sortKey: (t) => t.loadedAt,
          ),
          RecordColumn(id: 'goods', label: l10n.stockColGoods, flex: 3, cell: (context, t) => _TransferLines(transfer: t)),
          RecordColumn(
            id: 'state',
            label: l10n.stockColState,
            kind: RecordColumnKind.state,
            rank: 0,
            cell: (context, t) => Align(alignment: AlignmentDirectional.centerStart, child: _transferStateChip(context, t)),
          ),
          if (mayManage)
            RecordColumn(id: 'receive', label: l10n.stockTransferReceive, cell: (context, t) => _ReceiveButton(transfer: t, onReceive: () => receive(t))),
        ],
        cardBuilder: (context, t) => _TransferCard(
          transfer: t,
          route: route(t),
          day: dates.format(stockDayOf(ref, t.loadedAt)),
          onReceive: mayManage ? () => receive(t) : null,
        ),
      ),
    );
  }

  Future<void> _receive(BuildContext context, WidgetRef ref, String workspaceId, StockTransfer transfer) => StockSheetOpener(ref).open(
    context,
    workspaceId,
    what: 'receive',
    sheet: (choices) => _showReceiveSheet(
      context,
      ref.read(stockOperationsProvider),
      workspaceId: workspaceId,
      transfer: transfer,
      places: choices.places,
      separator: choices.separator,
    ),
    reads: [openTransfersProvider(workspaceId), ...stockLedgerReads],
  );
}

/// What a load still holds: one line per item on its way.
class _TransferLines extends StatelessWidget {
  const _TransferLines({required this.transfer});

  final StockTransfer transfer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final line in transfer.lines)
        if (!line.inTransit.isZero)
          Text(
            key: ValueKey('stock-transfer-line-${line.id}'),
            context.l10n.stockTransferLine(line.itemName, stockQuantityShown(context, line.inTransit, line.unit), appFormatOf(context).shownQuantity(line.loaded)),
          ),
    ],
  );
}

/// Part of the load arrived: something to finish; the rest is on its way.
StatusChip _transferStateChip(BuildContext context, StockTransfer transfer) => StatusChip(
  key: ValueKey('stock-transfer-status-${transfer.id}'),
  label: transfer.partlyReceived ? context.l10n.stockTransferStatusPartly : context.l10n.stockTransfersOnTheWay,
  tone: transfer.partlyReceived ? StatusTone.warn : StatusTone.info,
);

class _ReceiveButton extends StatelessWidget {
  const _ReceiveButton({required this.transfer, required this.onReceive});

  final StockTransfer transfer;
  final VoidCallback onReceive;

  @override
  // outlined: the page's one filled action is "Move goods" in its bar
  Widget build(BuildContext context) => OutlinedButton(
    key: ValueKey('stock-transfer-receive-${transfer.id}'),
    onPressed: onReceive,
    child: Text(context.l10n.stockTransferReceive),
  );
}

/// A load on its way as a card on a phone: the same facts and the same receive.
class _TransferCard extends StatelessWidget {
  const _TransferCard({required this.transfer, required this.route, required this.day, required this.onReceive});

  final StockTransfer transfer;
  final String route;
  final String day;
  final VoidCallback? onReceive;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onReceive = this.onReceive;
    return KitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(route, key: ValueKey('stock-transfer-${transfer.id}'), style: Theme.of(context).textTheme.titleSmall),
              ),
              _transferStateChip(context, transfer),
            ],
          ),
          Text(l10n.stockTransferLoadedOn(day), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          _TransferLines(transfer: transfer),
          if (onReceive != null)
            Align(alignment: AlignmentDirectional.centerEnd, child: _ReceiveButton(transfer: transfer, onReceive: onReceive)),
        ],
      ),
    );
  }
}

/// Receives what arrived of [transfer], all or in part; true when done.
Future<bool> _showReceiveSheet(
  BuildContext context,
  StockOperations operations, {
  required String workspaceId,
  required StockTransfer transfer,
  required List<StockPlaceConfig> places,
  required String separator,
}) {
  final l10n = context.l10n;
  final draft = _ReceiveDraft(transfer, places, appFormatOf(context).locale, separator);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockTransferReceiveTitle,
      submitLabel: l10n.stockTransferReceive,
      submitKey: const ValueKey('stock-receive-submit'),
      onDispose: draft.fields.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.submit(l10n, operations, workspaceId),
      builder: draft.build,
    ),
  );
}

class _ReceiveDraft {
  _ReceiveDraft(this.transfer, List<StockPlaceConfig> places, this.locale, this.separator)
    : lines = [for (final l in transfer.lines) if (!l.inTransit.isZero) l],
      targets = [
        for (final p in stockRealPlaces(places))
          if (stockSiteOf(p.id, places) == stockSiteOf(transfer.toLocationId, places)) p,
      ],
      to = transfer.toLocationId,
      fields = FormControllers({
        for (final l in transfer.lines)
          if (!l.inTransit.isZero) l.id: l.inTransit.text,
      });

  final StockTransfer transfer;
  final String locale;
  final String separator;
  final List<StockTransferLine> lines;
  final List<StockPlaceConfig> targets;
  final FormControllers fields;

  /// One per form: a retry of the same receive answers once.
  final String requestId = newRequestId();
  String to;

  ExactQuantity? _typed(StockTransferLine l) => stockQuantityOrNull(fields.text(l.id), locale: locale);

  FieldErrors validate(AppLocalizations l10n) {
    final errors = <String, String>{};
    var any = false;
    for (final l in lines) {
      final q = _typed(l);
      if (q == null || q < ExactQuantity.zero) {
        errors[l.id] = stockRefusalText(l10n, StockRefusal.quantityInvalid);
      } else if (q > l.inTransit) {
        errors[l.id] = stockRefusalText(l10n, StockRefusal.receiveOver);
      } else if (q > ExactQuantity.zero) {
        any = true;
      }
    }
    if (!any && errors.isEmpty && lines.isNotEmpty) errors[lines.first.id] = stockRefusalText(l10n, StockRefusal.quantityInvalid);
    return errors;
  }

  Future<String?> submit(AppLocalizations l10n, StockOperations operations, String workspaceId) async {
    return guardSave(
      domain: 'stock',
      message: 'goods were not received',
      requestId: requestId,
      action: () async {
        await operations.receive(workspaceId, transfer.id, [
          for (final l in lines)
            if ((_typed(l) ?? ExactQuantity.zero) > ExactQuantity.zero)
              (lineId: l.id, quantity: _typed(l)!.text, toLocationId: to),
        ], requestId);
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      Text(l10n.stockTransferReceiveHint, style: Theme.of(context).textTheme.bodySmall),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('stock-receive-to'),
        label: l10n.stockTransferReceiveTo,
        value: to,
        items: [for (final p in targets) (p.id, stockPlaceTitle(p, separator))],
        onChanged: (v) {
          to = v ?? to;
          refresh();
        },
      ),
      for (final l in lines) ...[
        const FormGap(),
        StockQuantityField(
          key: ValueKey('stock-receive-${l.id}'),
          controller: fields[l.id],
          fieldKey: l.id,
          label: l10n.stockTransferReceiveQuantity(l.itemName, l.unit),
        ),
      ],
    ];
  }
}
