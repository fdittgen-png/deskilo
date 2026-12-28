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
import '../../domain/till_pay_place.dart';
import '../../domain/till_reach.dart';
import '../../providers/till_providers.dart';
import '../counter_receipt_view.dart';
import '../till_key_face.dart';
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
import 'till_tool_cell.dart';

/// The height of one row of a laid-out till at the reader's text size: larger words need higher keys.
double tillRowHeight(BuildContext context) => 72 * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 1.6);

/// About how high [labels] stand as chips over a grid [width] pixels wide, never less than they are.
double _chipsHeight(BuildContext context, Iterable<String> labels, double width) {
  // the padding of a chip, and the mark of the chosen one
  final room = tillLabelsRoom(context, labels, width, padding: 64);
  return room.height * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 3);
}

/// How high page [page] of [layout] stands on the till over its grid, [width] pixels wide: its tabs, and what it says when
/// it has no item to ring up ([items]).
double tillAboveGrid(BuildContext context, TillLayout layout, List<TillKey> items, int page, double width) {
  final window = MediaQuery.sizeOf(context);
  final reached = tillReachableItems(layout, items, width: window.width, height: window.height);
  final missing = items.any((k) => k.canBeSold && !reached.contains(k.id));
  final tabs = layout.pages.length > 1 || missing
      ? _chipsHeight(context, [for (final p in layout.pages) p.name, if (missing) context.l10n.tillAllItems], width - 2 * AppSpacing.sm)
      : 0.0;
  final notice = tillEmptyPage(layout, page, items, width: window.width, height: window.height) == null ? 0.0 : MediaQuery.textScalerOf(context).scale(200);
  return tabs + notice + 2 * AppSpacing.sm;
}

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
    this.paysInBar = false,
    this.header,
  });

  /// Whether the total and the pay keys stand in the bar under the basket: then they are not drawn here.
  final bool paysInBar;

  /// What scrolls over the keys on a phone, such as the till's scan field.
  final Widget? header;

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
      builder: (context, state, _) => SizedBox.expand(
        child: TillWordsKey(
          buttonKey: key,
          onPressed: pays && (state.sold != null || state.card != null) ? null : _function(f),
          words: tillFunctionName(context.l10n, f),
        ),
      ),
    );
  }

  /// The basket cell: the till's basket when the till gave it, else its lines at a glance.
  Widget _basket(Key key) => TillToolCell(
    key: key,
    kind: TillWidgetKind.basket,
    bounded: widget.extras.basket != null,
    tool: (_, _) => widget.extras.basket ?? TillBasketTool(state: widget.session.state),
  );

  /// The keypad cell. Opened over the till it types where it would have typed in its cell: into the field that had the
  /// focus when it was opened, else the quantity of the next item, which its key then shows.
  Widget _keypad(Key key) => ListenableBuilder(
    key: key,
    listenable: Listenable.merge([_typed, _target]),
    builder: (context, _) {
      final at = _target.value;
      final typed = _typed.value.text;
      return TillToolCell(
        kind: TillWidgetKind.keypad,
        bounded: true,
        under: typed.isEmpty || at != null ? null : Text(typed, key: const ValueKey('till-tool-typed'), maxLines: 1, overflow: TextOverflow.ellipsis),
        tool: (context, close) => TillKeypadTool(
          typed: _typed,
          separator: decimalSeparatorOf(appFormatOf(context).locale),
          target: close == null ? _target : ValueNotifier(at),
          onDone: close,
        ),
      );
    },
  );

  /// The cash notes cell: rests in one key while there is nothing to pay.
  Widget _cashNotes(Key key) => ValueListenableBuilder<TillState>(
    key: key,
    valueListenable: widget.session.state,
    builder: (context, state, _) {
      final notes = tillNotesFor(state);
      final currency = state.draft?.totals.currency;
      return TillToolCell(
        kind: TillWidgetKind.cashNotes,
        labels: [for (final n in notes) appFormatOf(context).moneyIn(currency).formatMinor(n)],
        labelPadding: 34,
        rests: notes.isEmpty,
        tool: (_, close) => TillCashNotesTool(
          state: widget.session.state,
          onGiven: (given) {
            close?.call();
            widget.onPayCash(given);
          },
        ),
      );
    },
  );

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
        // where the scan field scrolls, the pages stand under it and scroll too
        final header = widget.header;
        final turned = tabs == null ? null : Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: tabs);
        final scrolled = header == null ? null : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [header, ?turned]);
        if (place.all) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (scrolled == null) ?turned,
              Expanded(
                child: TillKeys(
                  key: const ValueKey('till-layout-all-items'),
                  items: AsyncValue.data(widget.items),
                  onTap: _item,
                  scrollsWhole: scrolled != null,
                  header: scrolled,
                  nothing: TillNothingToSell(workspaceId: widget.session.workspaceId, tillId: widget.session.tillId),
                ),
              ),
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
              if (scrolled == null) ?turned,
              Expanded(child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [?scrolled, notice])))),
            ],
          );
        }
        final drawn = tillDrawnGrid(grid, paysInBar: widget.paysInBar);
        // the columns share what the padding leaves: shared out whole, the last one was cut by the edge
        final colWidth = (box.maxWidth - 2 * AppSpacing.sm) / grid.cols;
        final rowHeight = tillRowHeight(context);
        return SingleChildScrollView(
          key: const ValueKey('till-layout-keys'),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?header,
              ?tabs,
              ?notice,
              SizedBox(
                height: drawn.rows * rowHeight,
                child: Stack(
                  children: [
                    for (final (:index, :cell) in drawn.cells)
                      Positioned(
                        left: cell.col * colWidth,
                        top: cell.row * rowHeight,
                        width: cell.colSpan * colWidth - AppSpacing.xs,
                        height: cell.rowSpan * rowHeight - AppSpacing.xs,
                        child: _cell(context, cell, index),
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
          return TillWordsKey(buttonKey: key, look: TillWordsLook.outlined, onPressed: null, words: '${c.label}\n${l10n.tillLayoutGone}');
        }
        return TillItemKey(buttonKey: key, item: item, onPressed: () => _item(item));
      case TillWidgetKind.categoryKey:
        final target = c.targetPage;
        final opens = target != null && target >= 0 && target < widget.layout.pages.length;
        return TillWordsKey(
          buttonKey: key,
          look: TillWordsLook.tonal,
          onPressed: opens ? () => _go(target) : null,
          words: c.label.isEmpty ? tillWidgetName(l10n, c.kind) : c.label,
        );
      case TillWidgetKind.functionKey:
        return _functionKey(key, c.function!);
      case TillWidgetKind.keypad:
        return _keypad(key);
      case TillWidgetKind.calculator:
        final separator = decimalSeparatorOf(appFormatOf(context).locale);
        final mayPrice = ProviderScope.containerOf(context).read(mayOverrideTillPriceProvider);
        // the price is the member's to set only with the right; the dialog asks its reason and the server checks it again.
        // Without the right the push is refused in words (#4448), the line keeps the item's price
        return TillToolCell(
          key: key,
          kind: c.kind,
          bounded: true,
          // over the till it closes first: the price it asks and what it says stand on the till itself
          tool: (_, close) => TillCalculatorTool(
            onQuantity: (text) {
              close?.call();
              _onLast(text);
            },
            onAmount: (text) {
              close?.call();
              if (mayPrice) {
                unawaited(_pricing(discount: false, amount: text.replaceAll('.', separator)));
              } else {
                AppSnack.info(context, l10n.tillPriceNotAllowed);
              }
            },
          ),
        );
      case TillWidgetKind.scanField:
        return SingleChildScrollView(key: key, child: widget.extras.scan ?? const SizedBox.shrink());
      case TillWidgetKind.totalDisplay:
        return TillTotalTool(key: key, state: widget.session.state);
      case TillWidgetKind.basket:
        return _basket(key);
      case TillWidgetKind.cashNotes:
        return _cashNotes(key);
      case TillWidgetKind.customerNote:
        return TillToolCell(key: key, kind: c.kind, tool: (_, _) => TillNoteTool(session: widget.session));
      case TillWidgetKind.studioPasses:
        // #4578 -- the studio's passes, a key each, rung up as their catalogue item; none while the passes are off
        if (widget.extras.passes.isEmpty) return SizedBox.shrink(key: key);
        return TillToolCell(
          key: key,
          kind: c.kind,
          labels: [for (final p in widget.extras.passes) p.name],
          labelPadding: 48,
          tool: (_, close) => SingleChildScrollView(
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final p in widget.extras.passes)
                  FilledButton.tonal(
                    key: ValueKey('till-pass-${p.id}'),
                    onPressed: () {
                      close?.call();
                      _item(p);
                    },
                    child: Text(p.name, textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
        );
      case TillWidgetKind.unknown:
        // a kind this app does not know (a newer layout): the cell stays empty, never a dead key
        return SizedBox.shrink(key: key);
    }
  }
}
