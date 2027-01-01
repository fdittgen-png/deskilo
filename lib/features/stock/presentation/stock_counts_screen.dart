// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4172 (B) -- Stock counts (`/stock/counts`): what was counted against what
// the ledger held, with the state each count is in. A count that waits for
// approval says so, visibly; one the stock has moved since says it must be
// counted again and offers no apply. Whoever manages the stock counts; whoever
// may approve adjustments applies or rejects; the author or an approver
// cancels. Nothing moves by recording: only an applied count posts its
// difference. A refusal says why and changes nothing. A failed read says so
// and can be asked again, never shown as empty.
import 'dart:async' show unawaited;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/cash_reason.dart';
import '../../money/presentation/till_drawer/cash_reason_text.dart';
import '../../money/providers/till_drawer_providers.dart' show cashReasonsProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/goods_to_count.dart';
import '../domain/stock_config.dart';
import '../domain/stock_count_decisions.dart';
import '../domain/stock_page.dart';
import '../domain/stock_reversals.dart';
import '../domain/stock_sites.dart';
import '../providers/goods_to_count_providers.dart';
import '../providers/stock_providers.dart';
import 'goods_to_count_panel.dart';
import 'stock_config_text.dart';
import 'stock_move_sheets.dart' show StockPickField;
import 'stock_place_text.dart';
import 'stock_quantity_field.dart';
import 'stock_read_failed.dart';
import 'stock_sheet_opener.dart';

/// The counts of the stock: recorded, waiting for their approval, and decided.
class StockCountsScreen extends ConsumerStatefulWidget {
  const StockCountsScreen({super.key, this.addFirst = false});

  /// The way in from the empty stock page: the page opens with a new count already asked.
  final bool addFirst;

  @override
  ConsumerState<StockCountsScreen> createState() => _StockCountsScreenState();
}

class _StockCountsScreenState extends ConsumerState<StockCountsScreen> {
  /// Whether the count of the way in was asked: once, however often the page is drawn.
  bool _asked = false;

  /// Asks the count the address wants, as soon as the business is known and the person may count in it.
  void _askFirst(String workspaceId) {
    if (!widget.addFirst || _asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_count(workspaceId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final mayCount = held.contains(WorkspacePermission.manageStock);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId != null && mayCount) _askFirst(workspaceId);
    // #4795 slice 4 -- a Records page: the counts in a table at the desk, cards on a phone, "Count stock" in the bar
    return MasterListPage(
      title: l10n.stockCountsTitle,
      create: mayCount
          ? ListNew(
              key: const ValueKey('stock-count-open'),
              label: l10n.stockCountsOpen,
              onPressed: workspaceId == null ? null : () => _count(workspaceId),
            )
          : null,
      actions: [
        HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockReversals),
        if (workspaceId != null)
          StockReload(key: const ValueKey('stock-counts-reload'), reads: [stockCountsProvider(workspaceId), goodsToCountProvider(workspaceId)]),
      ],
      table: workspaceId == null
          ? const LoadingView()
          : Column(
              children: [
                // the goods to be counted never push the counts off the page: past a part of its height they scroll
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
                  child: SingleChildScrollView(
                    child: GoodsToCountPanel(workspaceId: workspaceId, onCount: mayCount ? (g) => unawaited(_count(workspaceId, g)) : null),
                  ),
                ),
                Expanded(
                  child: _Counts(
                    workspaceId: workspaceId,
                    decisions: StockCountDecisions(
                      mayApprove: held.contains(WorkspacePermission.approveStockAdjustments),
                      mayManage: mayCount,
                      memberId: ref.watch(myMemberProvider).value?.id,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Asks a new count in its sheet, of the article and place [about] names if one was chosen from the goods to be
  /// counted; both lists are read again when one was recorded.
  Future<void> _count(String workspaceId, [GoodsToCount? about]) async {
    // #4537 -- the business's reasons of a stock count's difference, where count reasons are on: a failed read opens the
    // sheet with the words alone
    final reasons = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockCountReasons)
        ? await guardRead(
            domain: 'stock',
            message: 'the count reasons could not be read',
            read: () => ref.read(cashReasonsProvider(workspaceId).future),
            fallback: (_) => const <CashReason>[], // empty-ok: unread, the count takes its words alone
          )
        : const <CashReason>[];
    if (!mounted) return;
    await StockSheetOpener(ref).open(
      context,
      workspaceId,
      what: 'count',
      sheet: (choices) => _showCountSheet(
        context,
        ref.read(stockReversalsProvider),
        workspaceId: workspaceId,
        choices: choices,
        reasons: cashReasonsFor(reasons, CashReasonProcess.stockCountDifference),
        about: about,
      ),
      reads: [stockCountsProvider(workspaceId), goodsToCountProvider(workspaceId)],
    );
  }
}

class _Counts extends ConsumerWidget {
  const _Counts({required this.workspaceId, required this.decisions});

  final String workspaceId;
  final StockCountDecisions decisions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final counts = ref.watch(stockCountsProvider(workspaceId));
    final items = {for (final i in ref.watch(stockItemsProvider(workspaceId)).value ?? const <StockItem>[]) i.id: i}; // empty-ok: a count is named by its ids
    final places = {for (final p in ref.watch(stockPlaceConfigsProvider(workspaceId)).value ?? const <StockPlaceConfig>[]) p.id: p}; // empty-ok: a count is named by its ids
    _CountView view(StockCountRow c) =>
        _CountView(count: c, item: items[c.itemId], place: places[c.locationId], decisions: decisions.on(c), workspaceId: workspaceId);
    return StockRead<List<StockCountRow>>(
      keyName: 'stock-counts',
      fills: true,
      value: counts,
      onRetry: () => ref.invalidate(stockCountsProvider(workspaceId)),
      isEmpty: (list) => list.isEmpty,
      empty: l10n.stockCountsEmpty,
      emptyIcon: Icons.fact_check_outlined,
      data: (list) => RecordsTable<StockCountRow>(
        tableId: 'stock-counts',
        rows: list,
        keyOf: (c) => c.countId,
        searchText: (c) => '${items[c.itemId]?.name ?? c.itemId} ${places[c.locationId]?.code ?? c.locationId}',
        // a count is decided by its own buttons, never by a tap on its row
        onOpen: (_) {},
        empty: const SizedBox.shrink(),
        columns: [
          RecordColumn(id: 'count', label: l10n.stockColCount, flex: 4, cell: (context, c) => view(c).line(context)),
          RecordColumn(id: 'state', label: l10n.stockColState, flex: 2, cell: (context, c) => view(c).state(context)),
          RecordColumn(id: 'decide', label: l10n.exportColumnNameDecision, flex: 3, cell: (context, c) => view(c).buttons(context)),
        ],
        cardBuilder: (context, c) => KitCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              view(c).line(context),
              const SizedBox(height: AppSpacing.xs),
              view(c).state(context),
              view(c).buttons(context),
            ],
          ),
        ),
      ),
    );
  }
}

/// One count as the table and its card draw it: the line, its state and the decisions the reader may take.
class _CountView {
  const _CountView({
    required this.count,
    required this.item,
    required this.place,
    required this.decisions,
    required this.workspaceId,
  });

  final StockCountRow count;
  final StockItem? item;
  final StockPlaceConfig? place;

  /// What the reader may decide on this count (StockCountDecisions).
  final List<StockCountDecision> decisions;
  final String workspaceId;

  bool get _open => count.state == StockCountState.recorded;

  Widget line(BuildContext context) {
    final unit = item?.unit ?? '';
    final difference = count.difference;
    // the quantities in the member's format (1,5 in French), the difference with its sign
    final sign = difference > ExactQuantity.zero ? '+' : '';
    return Text(
      key: ValueKey('stock-count-${count.countId}'),
      context.l10n.stockCountsLine(
        item?.name ?? count.itemId,
        place == null ? count.locationId : place!.code,
        stockQuantityShown(context, count.observed, unit),
        stockQuantityShown(context, count.baseline, unit),
        '$sign${stockQuantityShown(context, difference, unit)}',
      ),
    );
  }

  Widget state(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusChip(
          key: ValueKey('stock-count-state-${count.countId}'),
          label: switch (count.state) {
            StockCountState.recorded => l10n.stockCountsStateRecorded,
            StockCountState.applied => l10n.stockCountsStateApplied,
            StockCountState.rejected => l10n.stockCountsStateRejected,
            StockCountState.cancelled => l10n.stockCountsStateCancelled,
            StockCountState.unknown => l10n.stockStateUnknown,
          },
          // waiting for a decision, posted, refused, or nothing to act on
          tone: switch (count.state) {
            StockCountState.recorded => StatusTone.warn,
            StockCountState.applied => StatusTone.ok,
            StockCountState.rejected => StatusTone.due,
            StockCountState.cancelled || StockCountState.unknown => StatusTone.neutral,
          },
        ),
        if (_open && count.stale)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              l10n.stockCountsStale,
              key: ValueKey('stock-count-stale-${count.countId}'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  Widget buttons(BuildContext context) => _open ? _Decisions(view: this) : const SizedBox.shrink();
}

/// The decisions on an open count: apply, reject, cancel, each where the reader may take it.
class _Decisions extends ConsumerWidget {
  const _Decisions({required this.view});

  final _CountView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = view.count.countId;
    final decisions = view.decisions;
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        if (decisions.contains(StockCountDecision.apply))
          // tonal: the page's one filled action is "Count" in its bar
          FilledButton.tonal(
            key: ValueKey('stock-count-apply-$id'),
            onPressed: () => _decide(context, ref, StockCountDecision.apply),
            child: Text(l10n.stockCountsApply),
          ),
        if (decisions.contains(StockCountDecision.reject))
          OutlinedButton(
            key: ValueKey('stock-count-reject-$id'),
            onPressed: () => _decide(context, ref, StockCountDecision.reject),
            child: Text(l10n.stockCountsReject),
          ),
        if (decisions.contains(StockCountDecision.cancel))
          TextButton(
            key: ValueKey('stock-count-cancel-$id'),
            onPressed: () => _decide(context, ref, StockCountDecision.cancel),
            child: Text(l10n.stockCountsCancel),
          ),
      ],
    );
  }

  Future<void> _decide(BuildContext context, WidgetRef ref, StockCountDecision decision) async {
    final l10n = context.l10n;
    final workspaceId = view.workspaceId;
    final problem = await guardSave(
      domain: 'stock',
      message: 'a count was not decided',
      action: () async {
        await ref.read(stockReversalsProvider).decideCount(workspaceId, view.count.countId, decision, newRequestId());
        ref
          ..invalidate(stockOnHandWalkProvider)
          ..invalidate(stockMovementsWalkProvider);
      },
      problem: (e) => stockProblemText(l10n, e),
    );
    // decided or refused, the count is read again: a stale or decided count shows what the server holds
    ref.invalidate(stockCountsProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, problem);
  }
}

Future<bool> _showCountSheet(
  BuildContext context,
  StockReversals reversals, {
  required String workspaceId,
  required StockSheetChoices choices,
  List<CashReason> reasons = const [],
  GoodsToCount? about,
}) {
  final l10n = context.l10n;
  final draft = _CountDraft(choices.items, stockRealPlaces(choices.places), appFormatOf(context).locale, reasons, about);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockCountsOpen,
      submitLabel: l10n.stockCountsSubmit,
      submitKey: const ValueKey('stock-count-submit'),
      onDispose: draft.fields.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.submit(l10n, reversals, workspaceId),
      builder: draft.build,
    ),
  );
}

class _CountDraft {
  /// A count form, opened on the article and place of [about] where the business still has them.
  _CountDraft(this.items, this.places, this.locale, this.reasons, this.about) : fields = FormControllers({'observed': '', 'reason': ''}) {
    item = items.any((i) => i.id == about?.itemId) ? about?.itemId : null;
    place = places.any((p) => p.id == about?.locationId) ? about?.locationId : null;
  }

  /// The goods this count answers: its variant and lot go with the count of the same article.
  final GoodsToCount? about;

  final List<StockItem> items;
  final List<StockPlaceConfig> places;
  final String locale;

  /// #4537 -- the reasons a count's difference may name; empty where count reasons are off.
  final List<CashReason> reasons;
  String? reasonCode;
  final FormControllers fields;

  /// One identity per form: the count and the request, so a retry answers once.
  final String countId = newRequestId();
  final String requestId = newRequestId();
  String? item;
  String? place;

  StockItem? get chosen => items.where((i) => i.id == item).firstOrNull;

  ExactQuantity? get observed => stockQuantityOrNull(fields.text('observed'), locale: locale);

  FieldErrors validate(AppLocalizations l10n) => {
    if (item == null) 'item': l10n.stockRequiredItem,
    if (place == null) 'place': l10n.stockRequiredPlace,
    if (observed == null || observed! < ExactQuantity.zero) 'observed': stockRefusalText(l10n, StockRefusal.quantityInvalid),
  };

  Future<String?> submit(AppLocalizations l10n, StockReversals reversals, String workspaceId) async {
    return guardSave(
      domain: 'stock',
      message: 'a count was not recorded',
      requestId: requestId,
      action: () async {
        await reversals.recordCount(workspaceId, (
          countId: countId,
          itemId: item!,
          locationId: place!,
          observed: observed!.text,
          requestId: requestId,
          variantId: item == about?.itemId ? about?.variantId : null,
          lotId: item == about?.itemId ? about?.lotId : null,
          reason: fields.text('reason').trim(),
          reasonCode: reasonCode,
        ));
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      StockPickField(
        keyName: 'item',
        label: l10n.stockCountsItem,
        value: item,
        options: [for (final i in items) (i.id, i.name)],
        onPicked: (v) {
          item = v;
          refresh();
        },
      ),
      const FormGap(),
      StockPickField(
        keyName: 'place',
        label: l10n.stockCountsPlace,
        value: place,
        options: [for (final p in places) (p.id, p.name.isEmpty ? p.code : '${p.code} · ${p.name}')],
        onPicked: (v) {
          place = v;
          refresh();
        },
      ),
      const FormGap(),
      StockQuantityField(
        key: const ValueKey('stock-count-observed'),
        controller: fields['observed'],
        fieldKey: 'observed',
        // #5061 -- the unit is named once an item is chosen
        label: switch (chosen) {
          final c? => l10n.stockCountsObserved(stockUnitWord(l10n, c.unit)),
          null => l10n.stockCycleLineCounted,
        },
      ),
      if (reasons.isNotEmpty) ...[
        const FormGap(),
        AppDropdownField<String?>(
          key: const ValueKey('stock-count-reason-code'),
          label: l10n.stockCountsReasonCode,
          value: reasonCode,
          items: [(null, l10n.itemGroupNotSet), for (final r in reasons) (r.code, cashReasonLabel(l10n, r))],
          onChanged: (v) {
            reasonCode = v;
            refresh();
          },
        ),
      ],
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-count-reason'),
        controller: fields['reason'],
        fieldKey: 'reason',
        label: l10n.stockCountsReason,
      ),
    ];
  }
}
