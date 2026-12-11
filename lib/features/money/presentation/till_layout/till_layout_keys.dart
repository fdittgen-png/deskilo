// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till's keys as its published layout places them. A till without a published layout, or a business
// without till layouts, keeps the generated keys of #4366 unchanged. An item key whose item is no longer sold is shown
// "No longer for sale" and disabled: never a crash, and the rest of the sale goes on. #4448 part B -- a layout change never
// reaches an open sale: the device holds the layout it shows (tillLayoutShown); the published layout is read again each time a sale
// closes, and a newer one is offered ("Load the new layout") only while the basket is empty.
import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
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
import '../../domain/till_drawer_transport.dart';
import '../../domain/till_keypad.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_layout_hold.dart';
import '../../domain/till_print_job.dart';
import '../../providers/till_drawer_providers.dart';
import '../../providers/till_layout_providers.dart';
import '../../providers/till_printer_providers.dart';
import '../../providers/till_providers.dart';
import '../counter_receipt_view.dart';
import '../till_keypad_pad.dart';
import '../till_keys.dart';
import '../till_selection.dart';
import '../till_session.dart';
import '../till_text.dart';
import 'till_layout_live.dart';
import 'till_layout_tools.dart';
import 'till_layout_words.dart';
import 'till_price_dialogs.dart';

/// The height of one row of a laid-out till.
const double _rowHeight = 72;

class TillKeysOrLayout extends ConsumerStatefulWidget {
  const TillKeysOrLayout({
    super.key,
    required this.tillId,
    required this.items,
    required this.session,
    required this.onTap,
    required this.onPayCash,
    this.scan,
    this.basket,
  });

  final String? tillId;
  final AsyncValue<List<TillKey>> items;

  /// The till's own commands: the card, the next customer, a line taken out or given a quantity. Its business is the
  /// one whose layout is read.
  final TillSession session;

  /// An item key: rung up like a generated key, with the quantity typed on the keypad when there is one.
  final void Function(TillKey key, String? typed) onTap;

  /// Pays in cash: the cash window, or straight away with the amount a suggested note handed over (minor units).
  final void Function([int? givenMinor]) onPayCash;

  /// The till's scan field: in the layout's scan cell on a page that has one, else above the keys.
  final Widget? scan;

  /// #4872 -- the till's whole basket (its lines, the sale sold, the card's answer): in the layout's basket cell, so the
  /// till shows one basket. Null: the cell lists the lines alone.
  final Widget? basket;

  String get workspaceId => session.workspaceId;

  @override
  ConsumerState<TillKeysOrLayout> createState() => _TillKeysOrLayoutState();
}

class _TillKeysOrLayoutState extends ConsumerState<TillKeysOrLayout> {
  late bool _saleOpen = !widget.session.state.value.empty;

  @override
  void initState() {
    super.initState();
    widget.session.state.addListener(_onSale);
  }

  @override
  void dispose() {
    widget.session.state.removeListener(_onSale);
    super.dispose();
  }

  /// A sale that closes reads the published layout again: a newer one is then offered, never pushed into a sale.
  void _onSale() {
    final open = !widget.session.state.value.empty;
    if (open == _saleOpen) return;
    final till = widget.tillId;
    if (!open && till != null) ref.invalidate(tillPublishedLayoutProvider((workspaceId: widget.workspaceId, tillId: till)));
    setState(() => _saleOpen = open);
  }

  @override
  Widget build(BuildContext context) {
    final generated = TillKeys(key: const ValueKey('till-keys'), items: widget.items, onTap: (k) => widget.onTap(k, null));
    final till = widget.tillId;
    if (till == null || !ref.watch(tillLayoutsOnProvider)) {
      _announce(const {});
      return _framed(generated);
    }
    final read = ref.watch(tillPublishedLayoutProvider((workspaceId: widget.workspaceId, tillId: till)));
    final hold = ref.watch(tillLayoutHoldsProvider.select((m) => m[till] ?? const TillLayoutHold()));
    // the first layout this device meets is the one it shows, once it is read
    if (!hold.taken && read.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !(ref.read(tillLayoutHoldsProvider)[till]?.taken ?? false)) ref.read(tillLayoutHoldsProvider.notifier).take(till, read.value);
      });
    }
    final shown = tillLayoutShown(hold, read.value, saleOpen: _saleOpen);
    final laid = _laidOf(shown.layout);
    _announce(laid == null ? const {} : tillShownOnEveryPage(laid.layout, width: MediaQuery.sizeOf(context).width, height: MediaQuery.sizeOf(context).height));
    return _framed(
      laid ?? generated,
      scanInside: laid != null && tillLayoutHasScanCell(laid.layout),
      banner: !shown.offerNew
          ? (laid != null && laid.extras.passes.isEmpty && !tillLayoutKeysAnItem(laid.layout, {for (final k in laid.items) k.id})
              ? const TillLayoutNothingToSell()
              : null)
          : MaterialBanner(
              key: const ValueKey('till-layout-new'),
              content: Text(context.l10n.tillLayoutNewPublished),
              actions: [
                TextButton(
                  key: const ValueKey('till-layout-load-new'),
                  onPressed: () => ref.read(tillLayoutHoldsProvider.notifier).take(till, read.value),
                  child: Text(context.l10n.tillLayoutLoadNew),
                ),
              ],
            ),
    );
  }

  /// The keys under the scan field (unless the layout places it) and the new-layout banner.
  Widget _framed(Widget keys, {bool scanInside = false, Widget? banner}) {
    final scan = scanInside ? null : widget.scan;
    if (scan == null && banner == null) return keys;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?scan, ?banner, Expanded(child: keys)],
    );
  }

  /// Tells the basket what the layout shows (nothing for the generated keys), after this frame.
  void _announce(Set<Enum> shown) {
    final laid = ref.read(tillLaidOutProvider);
    if (setEquals(laid.value, shown)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => laid.value = shown);
  }

  _LaidOut? _laidOf(TillLayout? layout) {
    final sold = widget.items.value;
    // no layout, one with nothing to sell (#4543), or the items not read yet (or not readable): the generated keys stand
    if (layout == null || layout.pages.isEmpty || !layout.sells || sold == null) return null;
    return _LaidOut(
      key: const ValueKey('till-layout-laid-out'),
      layout: layout,
      items: sold,
      session: widget.session,
      extras: (
        copies: ref.watch(tillCopyPortProvider),
onOpenDrawer: ref.watch(tillPrinterOnProvider) ? () => unawaited(_openDrawer(context, ref)) : null,
        scan: widget.scan,
        basket: widget.basket,
        passes: ref.watch(tillPassKeysProvider(widget.workspaceId)),   // #4578
      ),
      onTap: widget.onTap,
      onPayCash: widget.onPayCash,
    );
  }


  /// #4368 / #4476 -- the Open drawer key: the drawer the till's printer drives opens, outside a sale. Said in words when
  /// the till's drawer is not its printer's, when no drawer is set on this device's printer, or when it did not open.
  Future<void> _openDrawer(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final settings = await ref.read(tillPrinterSettingsProvider.future);
    final TillDrawerTransport? transport;
    try {
      transport = (await ref.read(tillDrawerProvider(widget.workspaceId).future)).where((t) => t.id == widget.tillId).firstOrNull?.drawerTransport;
    } on Object catch (e, st) {
      // what opens the drawer is not known: no printer kicks it on a guess
      TraceLogger.instance.warn('money', 'the till\'s drawer transport was not read', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, l10n.tillDrawerKickFailed);
      return;
    }
    if (!context.mounted) return;
    if (transport == TillDrawerTransport.none || transport == TillDrawerTransport.terminal) {
      AppSnack.info(context, l10n.tillDrawerNotPrinter);
      return;
    }
    if (!printerOpensDrawer(transport, settings)) {
      AppSnack.info(context, l10n.tillDrawerNotSet);
      return;
    }
    try {
      await ref.read(receiptSenderProvider(settings)).send(tillPrintJob(settings: settings, kickDrawer: true));
      if (context.mounted) AppSnack.info(context, l10n.tillDrawerOpened);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the cash drawer did not open', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, l10n.tillDrawerKickFailed);
    }
  }
}

typedef _Extras = ({TillCopyPort? copies, VoidCallback? onOpenDrawer, Widget? scan, Widget? basket, List<TillKey> passes});

class _LaidOut extends StatefulWidget {
  const _LaidOut({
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
  final _Extras extras;
  final void Function(TillKey key, String? typed) onTap;
  final void Function([int? givenMinor]) onPayCash;

  @override
  State<_LaidOut> createState() => _LaidOutState();
}

class _LaidOutState extends State<_LaidOut> {
  int _page = 0;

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
    return LayoutBuilder(
      builder: (context, box) {
        final grids = pages[_page].grids;
        // the size the WINDOW reaches, or the largest one the page has below it (#4448: beside the basket the keys area of
        // a 1440 desk is about 860 wide, and measured there the desk and tablet grids were never laid out); the columns
        // still share the width the keys have
        // #4600 -- held tall or wide, a page's turned grid where it has one
        final window = MediaQuery.sizeOf(context);
        final grid = tillWindowGrid(grids, width: window.width, height: window.height);
        final colWidth = box.maxWidth / grid.cols;
        return SingleChildScrollView(
          key: const ValueKey('till-layout-keys'),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pages.length > 1)
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    for (var i = 0; i < pages.length; i++)
                      ChoiceChip(
                        key: ValueKey('till-layout-tab-$i'),
                        label: Text(pages[i].name),
                        selected: i == _page,
                        onSelected: (_) => setState(() => _page = i),
                      ),
                  ],
                ),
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
          onPressed: opens ? () => setState(() => _page = target) : null,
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
