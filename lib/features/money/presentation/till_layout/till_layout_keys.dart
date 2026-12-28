// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till's keys as its published layout places them. A till without a published layout, or a business
// without till layouts, keeps the generated keys of #4366 unchanged. #4448 part B -- a layout change never
// reaches an open sale: the device holds the layout it shows (tillLayoutShown); the published layout is read again each time a sale
// closes, and a newer one is offered ("Load the new layout") only while the basket is empty.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/counter_till.dart';
import '../../domain/till_drawer_transport.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_layout_hold.dart';
import '../../domain/till_pay_place.dart';
import '../../domain/till_print_job.dart';
import '../../domain/till_reach.dart';
import '../../domain/till_tool_room.dart';
import '../../providers/till_drawer_providers.dart';
import '../../providers/till_layout_providers.dart';
import '../../providers/till_printer_providers.dart';
import '../../providers/till_providers.dart';
import '../till_keys.dart';
import '../till_nothing_to_sell.dart';
import '../till_selection.dart';
import '../till_session.dart';
import 'till_laid_out.dart';

/// The till's keys: those its published layout places while an item can be reached on it, else the ones made from the items.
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
    this.room,
  });

  /// The room the till has for the keys as long as no keyboard is open, by whether the layout holds the basket itself.
  /// Null where nothing stands beside the keys to take the payment: the layout then keeps its total and its pay keys.
  final TillRoom Function({required bool withBasket})? room;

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
  /// Keeps the scan field, what is typed in it and the keyboard, wherever the field stands.
  final _scanPlace = GlobalKey();

  /// The till's scan field.
  Widget? get _scan => switch (widget.scan) { final scan? => KeyedSubtree(key: _scanPlace, child: scan), null => null };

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
    final window = MediaQuery.sizeOf(context);
    final phone = tillOnPhone(width: window.width, height: window.height);
    Widget generated(Widget? header) => TillKeys(
      key: const ValueKey('till-keys'),
      items: widget.items,
      onTap: (k) => widget.onTap(k, null),
      nothing: TillNothingToSell(workspaceId: widget.workspaceId, tillId: widget.tillId),
      scrollsWhole: phone,
      header: header,
    );
    final till = widget.tillId;
    if (till == null || !ref.watch(tillLayoutsOnProvider)) {
      _announce(const TillInSight());
      return _framed(generated, phone: phone);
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
    final layout = _sellingLayout(shown.layout);
    final paysInBar = layout != null && _paysInBar(layout, window);
    // all the items stand in the place of the pages: the layout's tools, its basket too, are not on the screen then
    final place = ref.watch(tillPlaceProvider);
    final all = layout != null && place.all;
    _announce(
      layout == null || all
          ? const TillInSight()
          : TillInSight.of(
              layout,
              width: window.width,
              height: window.height,
              paysInBar: paysInBar,
              emptyPage: tillEmptyPage(layout, place.page < layout.pages.length ? place.page : 0, widget.items.value ?? const [], width: window.width, height: window.height) != null, // empty-ok: a layout is drawn only once the items are read
            ),
    );
    return _framed(
      layout == null ? generated : (header) => _laidOut(layout, paysInBar: paysInBar, header: header),
      phone: phone,
      scanInside: layout != null && !all && tillLayoutHasScanCell(layout),
      banner: !shown.offerNew
          ? null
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

  /// The [keys] under the scan field (unless the layout places it) and the new-layout banner. On a [phone] these scroll
  /// with the keys while there is no room for them and two rows of keys at once, as above an open keyboard.
  Widget _framed(Widget Function(Widget? header) keys, {required bool phone, bool scanInside = false, Widget? banner}) {
    final scan = scanInside ? null : _scan;
    if (scan == null && banner == null) return keys(null);
    return LayoutBuilder(
      builder: (context, box) {
        final scrolls = phone && box.maxHeight < _scanHeight(context) + 2 * tillRowHeight(context);
        final header = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [?scan, ?banner]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!scrolls) header,
            // the keys keep their page and what is typed when the field over them starts to scroll with them
            Expanded(key: const ValueKey('till-keys-room'), child: keys(scrolls ? header : null)),
          ],
        );
      },
    );
  }

  /// About how high the scan field stands at the reader's text size.
  double _scanHeight(BuildContext context) => MediaQuery.textScalerOf(context).scale(72);

  /// Whether the total and the pay keys of [layout] stand in the bar on this [window].
  bool _paysInBar(TillLayout layout, Size window) {
    final phone = tillOnPhone(width: window.width, height: window.height);
    final withBasket = tillShownOnEveryPage(layout, width: window.width, height: window.height).contains(TillWidgetKind.basket);
    final room = widget.room?.call(withBasket: withBasket);
    if (room == null) return false;
    // the scan field takes the focus as the till opens, and on a phone the keyboard with it
    final beside = widget.scan == null
        ? 0.0
        : (phone ? tillKeyboardRoom : 0) + (tillLayoutHasScanCell(layout) ? 0 : _scanHeight(context));
    return tillPaysInBar(
      layout,
      width: window.width,
      height: window.height,
      room: room.height - beside,
      rowHeight: tillRowHeight(context),
      above: (page) => tillAboveGrid(context, layout, widget.items.value ?? const [], page, room.width), // empty-ok: a layout is drawn only once the items are read
    );
  }

  /// Tells the basket what the layout shows (nothing for the generated keys), after this frame.
  void _announce(TillInSight shown) {
    final laid = ref.read(tillLaidOutProvider);
    if (laid.value == shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => laid.value = shown);
  }

  /// The published [layout], or null where the keys made from the items stand: no layout, the items not read yet (or
  /// not readable), or no item and no pass that can be rung up on it at this size.
  TillLayout? _sellingLayout(TillLayout? layout) {
    final sold = widget.items.value;
    if (layout == null || layout.pages.isEmpty || sold == null) return null;
    final passes = ref.watch(tillPassKeysProvider(widget.workspaceId));
    final window = MediaQuery.sizeOf(context);
    final sells = tillReachableItems(layout, sold, width: window.width, height: window.height).isNotEmpty ||
        (passes.isNotEmpty && tillReachesKind(layout, TillWidgetKind.studioPasses, width: window.width, height: window.height));
    return sells ? layout : null;
  }

  /// [layout] drawn, with [header] over its keys on a phone.
  Widget _laidOut(TillLayout layout, {required bool paysInBar, required Widget? header}) => TillLaidOut(
      key: const ValueKey('till-layout-laid-out'),
      layout: layout,
      items: widget.items.value ?? const [], // empty-ok: a layout is drawn only once the items are read
      paysInBar: paysInBar,
      header: header,
      session: widget.session,
      extras: (
        copies: ref.watch(tillCopyPortProvider),
        onOpenDrawer: ref.watch(tillPrinterOnProvider) ? () => unawaited(_openDrawer(context, ref)) : null,
        scan: _scan,
        basket: widget.basket,
        passes: ref.watch(tillPassKeysProvider(widget.workspaceId)),
      ),
      onTap: widget.onTap,
      onPayCash: widget.onPayCash,
    );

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
