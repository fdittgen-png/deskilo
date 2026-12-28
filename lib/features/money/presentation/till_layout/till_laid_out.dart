// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A published layout drawn on the till: its pages, their keys and tools. An item key whose item is no longer sold is shown
// "No longer for sale" and disabled: never a crash, and the rest of the sale goes on. A page without an item says so, and
// every item the layout leaves out at this size is one tap away under "All items".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/counter_till.dart';
import '../../domain/till_keypad.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_reach.dart';
import '../../providers/till_providers.dart';
import '../counter_receipt_view.dart';
import '../till_keypad_pad.dart';
import '../till_keys.dart';
import '../till_nothing_to_sell.dart';
import '../till_selection.dart';
import '../till_session.dart';
import '../till_text.dart';
import 'till_layout_live.dart';
import 'till_layout_tools.dart';
import 'till_layout_words.dart';
import 'till_price_dialogs.dart';

/// The height of one row of a laid-out till.
const double _rowHeight = 72;

/// What the till hands its layout beside the items: where copies are printed, what opens the drawer, the scan field, the
/// basket and the studio's passes.
typedef TillLayoutExtras = ({TillCopyPort? copies, VoidCallback? onOpenDrawer, Widget? scan, Widget? basket, List<TillKey> passes});

/// The pages of a published layout as the till draws them, each key and tool with what it does; beside the pages, all the
/// items the business sells, for the ones this screen size places on no page.
class TillLaidOut extends ConsumerStatefulWidget {
  const TillLaidOut({
    super.key,
    required this.layout,
    required this.items,
    required this.session,
    required this.extras,
    required this.onTap,
    required this.onPayCash,
  });

  final TillLayout layout;
  final List<TillKey> items;
  final TillSession session;

  /// #4476 -- where the till prints copies of a receipt (null where it does not); #4368 -- opens the drawer the till's
  /// printer drives (null where the business prints no receipts); the till's scan field for a scan cell.
  final TillLayoutExtras extras;
  final void Function(TillKey key, String? typed) onTap;
  final void Function([int? givenMinor]) onPayCash;

  @override
  ConsumerState<TillLaidOut> createState() => _TillLaidOutState();
}

class _TillLaidOutState extends ConsumerState<TillLaidOut> {
  /// Shows page [page], or with [all] every item the business sells.
  void _go(int page, {bool all = false}) => ref.read(tillPlaceProvider.notifier).go(page, all: all);

  /// What the keypad has typed: the quantity of the next item key, or of the last line with Quantity ×.
  final _typed = ValueNotifier(const TillKeypadEntry());

  @override
  void dispose() {
    if (_announced) _separator.value = null;
    _typed.dispose();
    super.dispose();
  }

  /// The line the tools work on: the one touched last in the basket, else the last rung up (-1: none).
  int get _last => _selection.targetIn(widget.session.state.value.lines);
  late final TillSelection _selection = ProviderScope.containerOf(context).read(tillSelectionProvider);
  late final ValueNotifier<String?> _separator = ProviderScope.containerOf(context).read(tillKeypadSeparatorProvider);
  late final ValueNotifier<TillKeypadTarget?> _target = ProviderScope.containerOf(context).read(tillKeypadTargetProvider);
  bool _announced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // a till with a keypad in its layout offers the pad to the windows that open over it (a weight, a price, the cash handed over)
    if (!_announced && widget.layout.pages.any((p) => p.grids.values.any((g) => g.cells.any((c) => c.kind == TillWidgetKind.keypad)))) {
      _announced = true;
      _separator.value = decimalSeparatorOf(appFormatOf(context).locale);
    }
  }

  /// [quantity] onto the basket's last line; nothing when the basket is empty.
  void _onLast(String quantity) {
    if (_last >= 0) unawaited(widget.session.setQuantity(_last, quantity));
  }

  void _item(TillKey item) {
    final typed = _typed.value;
    _typed.value = const TillKeypadEntry();
    widget.onTap(item, typed.isEmpty ? null : typed.text);
  }

  /// A function key. #4820 -- a sale sold or waiting for the card's answer takes no other payment: its pay keys rest.
  Widget _functionKey(Key key, TillFunction f) {
    final pays = f == TillFunction.payCash || f == TillFunction.payCard;
    return ValueListenableBuilder<TillState>(
      valueListenable: widget.session.state,
      builder: (context, state, _) => FilledButton(
        key: key,
        onPressed: pays && (state.sold != null || state.card != null) ? null : _function(f),
        child: Text(tillFunctionName(context.l10n, f), textAlign: TextAlign.center),
      ),
    );
  }

  /// The basket cell: the till's whole basket when the till gave it (#4872), else its lines alone.
  Widget _basket(Key key) {
    final basket = widget.extras.basket;
    return basket == null ? TillBasketTool(key: key, state: widget.session.state) : KeyedSubtree(key: key, child: basket);
  }

  VoidCallback? _function(TillFunction f) => switch (f) {
    TillFunction.payCash => () => widget.onPayCash(),
    TillFunction.payCard => () => unawaited(widget.session.payCard()),
    TillFunction.nextCustomer => widget.session.next,
    TillFunction.voidLine => () {
      if (_last >= 0) unawaited(widget.session.remove(_last));
    },
    TillFunction.quantityTimes => () {
      final typed = _typed.value;
      _typed.value = const TillKeypadEntry();
      if (!typed.isEmpty) _onLast(typed.text);
    },
    TillFunction.priceOverride => () => unawaited(_pricing(discount: false)),
    TillFunction.lineDiscount => () => unawaited(_pricing(discount: true)),
    TillFunction.reprintLast => () => unawaited(_reprint()),
    TillFunction.openDrawer => widget.extras.onOpenDrawer,
    TillFunction.depositReturn => _depositReturn,
    _ => null,
  };

  /// #4478 -- the deposit of the last item rung up, brought back: the keypad's number of them, or one.
  void _depositReturn() {
    final lines = widget.session.state.value.lines;
    final last = lines.lastWhere((l) => !l.returned && l.depositFor == null, orElse: () => const TillLine(itemId: '', name: '', quantity: '', unit: ''));
    final depositId = widget.items.where((k) => k.id == last.itemId).firstOrNull?.depositItemId;
    final deposit = depositId == null ? null : widget.items.where((k) => k.id == depositId).firstOrNull;
    if (deposit == null) {
      AppSnack.info(context, context.l10n.tillReturnNoDeposit);
      return;
    }
    final typed = _typed.value;
    _typed.value = const TillKeypadEntry();
    unawaited(widget.session.addReturn(itemId: deposit.id, name: deposit.name, unit: deposit.unit, quantity: typed.isEmpty ? '1' : typed.text));
  }

  /// #4476 -- the last sale's receipt again, counted by the server as its next copy and shown marked as that copy.
  Future<void> _reprint() async {
    final l10n = context.l10n;
    final receipt = widget.session.lastSold;
    final copies = widget.extras.copies;
    if (receipt == null || copies == null) {
      AppSnack.info(context, l10n.tillNothingToReprint);
      return;
    }
    try {
      final n = await copies.copy(widget.session.workspaceId, requestId: newRequestId(), receiptId: receipt);
      if (!mounted) return;
      await showCounterReceiptSheet(context, workspaceId: widget.session.workspaceId, receiptId: receipt, copy: n);
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'a receipt copy was not printed', error: e, stackTrace: st);
      if (mounted) AppSnack.error(context, tillProblemText(l10n, e));
    }
  }

  /// #4476 -- the last line at another price with its reason, or with a discount: the keypad's number is the start.
  Future<void> _pricing({required bool discount, String? amount}) async {
    if (_last < 0) {
      AppSnack.info(context, context.l10n.tillRingUpFirst);
      return;
    }
    final index = _last;
    final line = widget.session.state.value.lines[index];
    final typed = amount ?? (_typed.value.isEmpty ? null : _typed.value.text);
    _typed.value = const TillKeypadEntry();
    if (discount) {
      final percent = await showTillDiscountDialog(context, line, typed: typed);
      if (percent != null) await widget.session.setPricing(index, discount: percent);
    } else {
      final set = await showTillPriceDialog(context, line, typed: typed, workspaceId: widget.session.workspaceId);
      if (set != null) await widget.session.setPricing(index, price: set.price, reason: set.reason, reasonCode: set.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.layout.pages;
    final place = ref.watch(tillPlaceProvider);
    final page = place.page < pages.length ? place.page : 0;
    return LayoutBuilder(
      builder: (context, box) {
        final grids = pages[page].grids;
        // the size the WINDOW reaches, or the largest one the page has below it (#4448: beside the basket the keys area of
        // a 1440 desk is about 860 wide, and measured there the desk and tablet grids were never laid out); the columns
        // still share the width the keys have
        // #4600 -- held tall or wide, a page's turned grid where it has one
        final window = MediaQuery.sizeOf(context);
        final reached = tillReachableItems(widget.layout, widget.items, width: window.width, height: window.height);
        final tabs = _tabs(page, all: place.all, missing: widget.items.any((k) => k.canBeSold && !reached.contains(k.id)));
        if (place.all) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: tabs),
              Expanded(child: TillKeys(key: const ValueKey('till-layout-all-items'), items: AsyncValue.data(widget.items), onTap: _item,
                  nothing: TillNothingToSell(workspaceId: widget.session.workspaceId, tillId: widget.session.tillId))),
            ],
          );
        }
        final empty = tillEmptyPage(widget.layout, page, widget.items, width: window.width, height: window.height);
        final grid = tillWindowGrid(grids, width: window.width, height: window.height);
        final notice = empty == null
            ? null
            : TillEmptyPageNotice(
                kind: empty,
                page: pages[page].name,
                onAllItems: () => _go(page, all: true),
                workspaceId: widget.session.workspaceId,
                tillId: widget.session.tillId,
              );
        // a page without any cell: the notice stands where the grid would
        if (notice != null && grid.cells.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (tabs != null) Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: tabs),
              Expanded(child: Center(child: SingleChildScrollView(child: notice))),
            ],
          );
        }
        final colWidth = box.maxWidth / grid.cols;
        return SingleChildScrollView(
          key: const ValueKey('till-layout-keys'),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?tabs,
              ?notice,
              SizedBox(
                height: grid.rows * _rowHeight,
                child: Stack(
                  children: [
                    for (var i = 0; i < grid.cells.length; i++)
                      Positioned(
                        left: grid.cells[i].col * colWidth,
                        top: grid.cells[i].row * _rowHeight,
                        width: grid.cells[i].colSpan * colWidth - AppSpacing.xs,
                        height: grid.cells[i].rowSpan * _rowHeight - AppSpacing.xs,
                        child: _cell(context, grid.cells[i], i),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The pages of the layout and, where an item that can be sold is on none of them at this size ([missing]), all the items:
  /// nobody needs another screen or a scanner to sell it. Null where there is nothing to choose.
  Widget? _tabs(int page, {required bool all, required bool missing}) {
    final pages = widget.layout.pages;
    if (pages.length < 2 && !missing && !all) return null;
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < pages.length; i++)
          ChoiceChip(
            key: ValueKey('till-layout-tab-$i'),
            label: Text(pages[i].name),
            selected: !all && i == page,
            onSelected: (_) => _go(i),
          ),
        if (missing || all)
          ChoiceChip(
            key: const ValueKey('till-layout-tab-all'),
            label: Text(context.l10n.tillAllItems),
            selected: all,
            onSelected: (_) => _go(page, all: true),
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, TillCell c, int i) {
    final l10n = context.l10n;
    final key = ValueKey('till-layout-key-$i');
    switch (c.kind) {
      case TillWidgetKind.itemKey:
        final item = widget.items.where((k) => k.id == c.itemId).firstOrNull;
        if (item == null) {
          return OutlinedButton(key: key, onPressed: null, child: Text('${c.label}\n${l10n.tillLayoutGone}', textAlign: TextAlign.center));
        }
        return FilledButton.tonal(key: key, onPressed: () => _item(item), child: tillKeyLabel(context, item));
      case TillWidgetKind.categoryKey:
        final target = c.targetPage;
        final opens = target != null && target >= 0 && target < widget.layout.pages.length;
        return FilledButton.tonal(
          key: key,
          onPressed: opens ? () => _go(target) : null,
          child: Text(c.label.isEmpty ? tillWidgetName(l10n, c.kind) : c.label, textAlign: TextAlign.center),
        );
      case TillWidgetKind.functionKey:
        return _functionKey(key, c.function!);
      case TillWidgetKind.keypad:
        return TillKeypadTool(key: key, typed: _typed, separator: decimalSeparatorOf(appFormatOf(context).locale), target: _target);
      case TillWidgetKind.calculator:
        final separator = decimalSeparatorOf(appFormatOf(context).locale);
        final mayPrice = ProviderScope.containerOf(context).read(mayOverrideTillPriceProvider);
        // the price is the member's to set only with the right; the dialog asks its reason and the server checks it again.
        // Without the right the push is refused in words (#4448), the line keeps the item's price
        return TillCalculatorTool(
          key: key,
          onQuantity: _onLast,
          onAmount: mayPrice
              ? (text) => unawaited(_pricing(discount: false, amount: text.replaceAll('.', separator)))
              : (_) => AppSnack.info(context, l10n.tillPriceNotAllowed),
        );
      case TillWidgetKind.scanField:
        return SingleChildScrollView(key: key, child: widget.extras.scan ?? const SizedBox.shrink());
      case TillWidgetKind.totalDisplay:
        return TillTotalTool(key: key, state: widget.session.state);
      case TillWidgetKind.basket:
        return _basket(key);
      case TillWidgetKind.cashNotes:
        return TillCashNotesTool(key: key, state: widget.session.state, onGiven: widget.onPayCash);
      case TillWidgetKind.customerNote:
        return TillNoteTool(key: key, session: widget.session);
      case TillWidgetKind.studioPasses:
        // #4578 -- the studio's passes, a key each, rung up as their catalogue item; none while the passes are off
        return SingleChildScrollView(
          key: key,
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final p in widget.extras.passes)
                FilledButton.tonal(key: ValueKey('till-pass-${p.id}'), onPressed: () => _item(p), child: Text(p.name, textAlign: TextAlign.center)),
            ],
          ),
        );
      case TillWidgetKind.unknown:
        // a kind this app does not know (a newer layout): the cell stays empty, never a dead key
        return SizedBox.shrink(key: key);
    }
  }
}
