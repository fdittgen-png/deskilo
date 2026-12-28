// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till's keys as its published layout places them. A till without a published layout, or a business
// without till layouts, keeps the generated keys of #4366 unchanged. #4448 part B -- a layout change never
// reaches an open sale: the device holds the layout it shows (tillLayoutShown); the published layout is read again each time a sale
// closes, and a newer one is offered ("Load the new layout") only while the basket is empty.
import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/counter_till.dart';
import '../../domain/till_drawer_transport.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_layout_hold.dart';
import '../../domain/till_print_job.dart';
import '../../domain/till_reach.dart';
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
    final generated = TillKeys(
      key: const ValueKey('till-keys'),
      items: widget.items,
      onTap: (k) => widget.onTap(k, null),
      nothing: TillNothingToSell(workspaceId: widget.workspaceId, tillId: widget.tillId),
    );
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
    // all the items stand in the place of the pages: the layout's tools, its basket too, are not on the screen then
    final all = laid != null && ref.watch(tillPlaceProvider).all;
    _announce(laid == null || all ? const {} : tillShownOnEveryPage(laid.layout, width: MediaQuery.sizeOf(context).width, height: MediaQuery.sizeOf(context).height));
    return _framed(
      laid ?? generated,
      scanInside: laid != null && !all && tillLayoutHasScanCell(laid.layout),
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

  /// The published [layout] drawn, or null where the keys made from the items stand: no layout, the items not read yet (or
  /// not readable), or no item and no pass that can be rung up on it at this size.
  TillLaidOut? _laidOf(TillLayout? layout) {
    final sold = widget.items.value;
    if (layout == null || layout.pages.isEmpty || sold == null) return null;
    final passes = ref.watch(tillPassKeysProvider(widget.workspaceId));
    final window = MediaQuery.sizeOf(context);
    final sells = tillReachableItems(layout, sold, width: window.width, height: window.height).isNotEmpty ||
        (passes.isNotEmpty && tillReachesKind(layout, TillWidgetKind.studioPasses, width: window.width, height: window.height));
    if (!sells) return null;
    return TillLaidOut(
      key: const ValueKey('till-layout-laid-out'),
      layout: layout,
      items: sold,
      session: widget.session,
      extras: (
        copies: ref.watch(tillCopyPortProvider),
onOpenDrawer: ref.watch(tillPrinterOnProvider) ? () => unawaited(_openDrawer(context, ref)) : null,
        scan: widget.scan,
        basket: widget.basket,
        passes: passes,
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
