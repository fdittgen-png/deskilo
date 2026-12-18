// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4434 (G19) -- "Where is it" (`/stock/where/:itemId`, optionally `?lot=`): every place that holds the item with the quantity,
// variant and lot, now or on a day chosen; the goods on the road with their from and to; what left to a customer or a loss
// or came back, with the movement that moved it; the pieces with their place, state and tags. The real places add up to
// what the item holds, and the screen says so. A failed read says so and can be asked again; it is never an empty list.
// #4432: a place row with a lot, and a piece, open "Every movement" of that lot or piece.
// #5225: on site and on the road are told apart, each said once; a place outside says which way the goods went; places
// and units read as the stock's lists read them.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/date_field.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../money/providers/business_day_provider.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_where_is.dart';
import '../providers/stock_providers.dart';
import 'stock_chain_section.dart';
import 'stock_place_text.dart';
import 'stock_read_failed.dart';

class StockWhereIsScreen extends ConsumerStatefulWidget {
  const StockWhereIsScreen({required this.itemId, this.lotId, super.key});

  final String itemId;
  final String? lotId;

  @override
  ConsumerState<StockWhereIsScreen> createState() => _State();
}

class _State extends ConsumerState<StockWhereIsScreen> {
  /// The end of the day chosen, or null for now.
  DateTime? _at;

  /// What the item held when the day typed or picked was over (the start of the next day); today (or nothing readable) is now, never a time to come.
  void _day(DateRead read, DateTime today) {
    final day = read.date;
    setState(() => _at = day == null || !day.isBefore(today) ? null : DateUtils.addDaysToDate(day, 1));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      appBar: pageBar(context, title: l10n.stockWhereIsTitle, actions: [HelpDot(l10n.stockWhereIsTitle, anchor: MoneyHelpAnchor.moneyStockWhereIs)]),
      body: workspaceId == null ? const LoadingView() : _body(context, ref, workspaceId),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, String workspaceId) {
    final provider = stockWhereIsAnswerProvider((workspaceId: workspaceId, itemId: widget.itemId, lotId: widget.lotId, at: _at));
    return ref
        .watch(provider)
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => StockReadFailed(keyName: 'stock-where', error: e, onRetry: () => ref.invalidate(provider)),
          data: (a) => _Answer(
            answer: a,
            workspaceId: workspaceId,
            at: _at,
            today: ref.watch(businessDayProvider),
            onDay: (read) => _day(read, ref.read(businessDayProvider)),
            onNow: () => setState(() => _at = null),
          ),
        );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({required this.answer, required this.workspaceId, required this.at, required this.today, required this.onDay, required this.onNow});

  final WhereIsAnswer answer;
  final String workspaceId;
  final DateTime? at;
  final DateTime today;
  final ValueChanged<DateRead> onDay;
  final VoidCallback onNow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // #5225 -- the places by the words the stock's lists use: the full address of a shelf, the app's word for a supplier.
    final words = _Words(byId: stockPlaceWords(ref, l10n, workspaceId), byCode: stockPlaceWordsByCode(ref, l10n, workspaceId));
    final road = answer.onTheRoad;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text(answer.itemName, key: const ValueKey('stock-where-item'), style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        // #5225 -- what is on site and what is on the road, each once; never one total that mixes the two.
        Text(l10n.stockWhereIsOnSite(_quantity(context, answer.onSite, answer.unit)), key: const ValueKey('stock-where-on-hand'), style: theme.textTheme.titleMedium),
        if (!road.isZero) Text(l10n.stockWhereIsOnRoad(_quantity(context, road, answer.unit)), key: const ValueKey('stock-where-on-road'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.sm),
        _DateChips(at: at, today: today, onDay: onDay, onNow: onNow),
        const SizedBox(height: AppSpacing.md),
        ..._places(context, answer, workspaceId, words),
        ..._transit(context, answer, words),
        ..._away(context, answer, words),
        ..._pieces(context, answer, at, workspaceId),
      ],
    );
  }
}

/// The places as the stock's lists name them, by id and by code; a place they do not know keeps the answer's code.
class _Words {
  const _Words({required this.byId, required this.byCode});

  final Map<String, String> byId;
  final Map<String, String> byCode;

  String place(WhereIsPlace p) => byId[p.locationId] ?? _placeTitle(p);
  String code(String code) => byCode[code] ?? code;
}

/// #5225 -- a quantity with its unit, in the reader's words ("6 pieces", "2.5 kg").
String _quantity(BuildContext context, ExactQuantity q, String unit) => stockQuantityText(context.l10n, q, appFormatOf(context).shownQuantity(q), unit);

String _what(BuildContext context, WhereIsPlace p) {
  final l10n = context.l10n;
  return [
    if (p.variantLabel != null) p.variantLabel!,
    if (p.lotCode == null || p.lotId == null) l10n.stockNoLot else l10n.stockLotLabel(p.lotCode!),
  ].join(' \u00b7 ');
}

String _placeTitle(WhereIsPlace p) => p.locationName.isEmpty ? p.locationCode : '${p.locationCode} \u00b7 ${p.locationName}';

class _DateChips extends StatelessWidget {
  const _DateChips({required this.at, required this.today, required this.onDay, required this.onNow});

  final DateTime? at;
  final DateTime today;
  final ValueChanged<DateRead> onDay;
  final VoidCallback onNow;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(key: const ValueKey('stock-where-now'), label: Text(l10n.stockWhereIsNow), selected: at == null, onSelected: (_) => onNow()),
        SizedBox(
          width: 240,
          child: AppDateField(
            key: const ValueKey('stock-where-date'),
            label: l10n.stockWhereIsPickDate,
            value: at,
            first: DateUtils.addMonthsToMonthDate(today, -120),
            last: today,
            onChanged: onDay,
          ),
        ),
      ],
    );
  }
}

List<Widget> _places(BuildContext context, WhereIsAnswer answer, String workspaceId, _Words words) {
  final l10n = context.l10n;
  final here = answer.onSitePlaces.toList();
  return [
    if (here.isEmpty) Text(l10n.stockWhereIsNowhere, key: const ValueKey('stock-where-nowhere')),
    for (final p in here)
      ListTile(
        key: ValueKey('stock-where-place-${p.locationId}-${p.variantId ?? ''}-${p.lotId ?? ''}'),
        contentPadding: EdgeInsets.zero,
        title: Text(words.place(p)),
        subtitle: Text(_what(context, p)),
        trailing: Text(_quantity(context, p.quantity, answer.unit), style: Theme.of(context).textTheme.titleMedium),
        onTap: p.lotId == null ? null : () => showStockChainSheet(context, workspaceId: workspaceId, lotId: p.lotId),
      ),
  ];
}

/// #5225 -- the road once: each transfer with its from and to now; at a past day (a transfer keeps no past states) the
/// ledger's road balance alone. Each row opens Transfers, where the loads on the road are received; that page lists the
/// open loads and takes no filter, so a past day's row opens it as it is.
List<Widget> _transit(BuildContext context, WhereIsAnswer answer, _Words words) {
  final l10n = context.l10n;
  final transit = answer.transit ?? const <WhereIsTransit>[];
  final road = answer.onTheRoad;
  if (transit.isEmpty && road.isZero) return const [];
  return [
    _Heading(l10n.stockWhereIsTransit),
    for (final t in transit)
      ListTile(
        key: ValueKey('stock-where-transit-${t.transferId}-${t.lotId ?? ''}'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockWhereIsTransitLine(words.code(t.fromCode), words.code(t.toCode))),
        trailing: Text(_quantity(context, t.quantity, answer.unit), style: Theme.of(context).textTheme.titleMedium),
        onTap: () => _openTransfers(context),
      ),
    if (transit.isEmpty)
      ListTile(
        key: const ValueKey('stock-where-transit-total'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockWhereIsOnRoad(_quantity(context, road, answer.unit))),
        onTap: () => _openTransfers(context),
      ),
  ];
}

void _openTransfers(BuildContext context) => unawaited(context.push(Routes.stockTransfers));

/// #5225 -- a place outside says which way the goods went, never a signed balance: "54 pieces came in", "2 pieces went out".
List<Widget> _away(BuildContext context, WhereIsAnswer answer, _Words words) {
  final l10n = context.l10n;
  final away = answer.outside.toList();
  if (away.isEmpty && answer.documents.isEmpty) return const [];
  final small = Theme.of(context).textTheme.bodySmall;
  return [
    _Heading(l10n.stockWhereIsAway),
    for (final p in away)
      ListTile(
        key: ValueKey('stock-where-away-${p.locationId}-${p.lotId ?? ''}'),
        contentPadding: EdgeInsets.zero,
        title: Text(words.place(p)),
        subtitle: Text(_what(context, p)),
        trailing: Text(
          p.cameIn ? l10n.stockWhereIsCameIn(_quantity(context, -p.quantity, answer.unit)) : l10n.stockWhereIsWentOut(_quantity(context, p.quantity, answer.unit)),
          key: ValueKey('stock-where-away-amount-${p.locationId}-${p.lotId ?? ''}'),
        ),
      ),
    for (final d in answer.documents)
      ListTile(
        key: ValueKey('stock-where-document-${d.movementId}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text('${stockMoveReasonText(l10n, d.reason)} \u00b7 ${words.code(d.fromCode)} \u2192 ${words.code(d.toCode)}'),
        subtitle: Text(appFormatOf(context).date(d.occurredAt)),
        trailing: Text(_quantity(context, d.quantity, answer.unit), style: small),
      ),
  ];
}

List<Widget> _pieces(BuildContext context, WhereIsAnswer answer, DateTime? at, String workspaceId) {
  final l10n = context.l10n;
  final pieces = answer.pieces;
  if (pieces == null || pieces.isEmpty) return const [];
  final known = answer.piecesKnownFrom;
  return [
    _Heading(l10n.stockWhereIsPieces),
    for (final p in pieces)
      ListTile(
        key: ValueKey('stock-where-piece-${p.pieceId}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(p.tags.isEmpty ? p.pieceId : p.tags.join(', ')),
        subtitle: Text('${p.locationCode} \u00b7 ${p.state}'),
        trailing: IconButton(
          key: ValueKey('stock-where-piece-chain-${p.pieceId}'),
          tooltip: l10n.stockChainOpen,
          icon: const Icon(Icons.timeline),
          onPressed: () => showStockChainSheet(context, workspaceId: workspaceId, pieceId: p.pieceId),
        ),
      ),
    if (answer.piecesMore) Text(l10n.stockWhereIsPiecesMore, key: const ValueKey('stock-where-pieces-more'), style: Theme.of(context).textTheme.bodySmall),
    if (at != null && known != null && at.isBefore(known))
      Text(l10n.stockWhereIsPiecesFrom(appFormatOf(context).date(known)), key: const ValueKey('stock-where-pieces-from'), style: Theme.of(context).textTheme.bodySmall),
  ];
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}
