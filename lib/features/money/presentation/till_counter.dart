// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 (CS4), #4746 -- the till selling, once its gates let it: a tap rings an item up (a weighed one asks the weight, an
// age-limited one the age, one with a deposit adds it), a line's quantity is typed on it, a scanned code rings up what it
// names, and the basket is paid in cash or by card. The session prices and sells; this surface only asks and shows.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/scan/scan_scope.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/counter_till.dart';
import '../domain/till_drawer.dart';
import '../domain/till_layout.dart' show TillWidgetKind;
import '../domain/till_quantity.dart';
import '../providers/till_providers.dart';
import 'counter_receipt_view.dart';
import 'till_basket.dart';
import 'till_cash_dialog.dart';
import 'till_layout/till_layout_keys.dart';
import 'till_note_dialog.dart';
import 'till_offline_mode.dart';
import 'till_offline_panel.dart';
import 'till_offline_report.dart';
import 'till_prompts.dart';
import 'till_scan.dart';
import 'till_selection.dart' show tillLaidOutProvider;
import 'till_session.dart';
import 'till_weigh_dialog.dart';

/// What a code scanned at the till rings up, as the route reads it from the stock (#4436).
typedef TillScanReader = Future<TillScan> Function(String code);

/// #4746 -- the till selling: the keys or the published layout, the basket, the scan, the offline sale and the payment,
/// on [till] when the business runs till sessions.
class TillCounter extends ConsumerStatefulWidget {
  const TillCounter({
    super.key,
    required this.workspaceId,
    required this.keys,
    this.till,
    this.scan,
    required this.currency,
  });

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  /// The till this sale is made on; null for a business that does not run till sessions.
  final DrawerTill? till;

  @override
  ConsumerState<TillCounter> createState() => _TillCounterState();
}

class _TillCounterState extends ConsumerState<TillCounter> {
  late final TillSession _session = ref.read(
    tillSessionProvider(widget.workspaceId),
  )
    ..tillId = widget.till?.id
    ..currency = widget.currency;
  OfflineReport? _reported;
  String? _soldSeen;

  @override
  void initState() {
    super.initState();
    _configureOffline();
    _session.offline.addListener(_offlineChanged);
    _session.state.addListener(_saleChanged);
    _cachePrices();
  }

  @override
  void didUpdateWidget(TillCounter old) {
    super.didUpdateWidget(old);
    if (old.keys != widget.keys) _cachePrices();
  }

  @override
  void dispose() {
    _session.offline.removeListener(_offlineChanged);
    _session.state.removeListener(_saleChanged);
    _session.leave();
    super.dispose();
  }

  /// #4373 -- the till sells offline when the business has it on and a session is open on the till being used.
  void _configureOffline() {
    final till = widget.till;
    final session = till?.session;
    if (till == null || session == null || !ref.read(tillOfflineEnabledProvider)) {
      _session.configureOffline(null);
      return;
    }
    _session.configureOffline(
      TillOfflineKit(
        queue: ref.read(tillOfflineQueueProvider((workspaceId: widget.workspaceId, tillId: till.id))),
        port: ref.read(tillOfflinePortProvider),
        currency: widget.currency,
        minorDigits: Currencies.minorDigits(widget.currency),
        now: () => ref.read(clockProvider).now(),
      ),
      sessionId: session.id,
    );
  }

  /// The prices the device falls back on are the ones the keys carry, read while the connection is there.
  void _cachePrices() {
    final keys = widget.keys.value;
    if (keys != null) unawaited(_session.cacheOfflinePrices(keys));
  }

  /// #4958 -- the keys read the stock again once the server made a sale, whatever paid it (cash, a card accepted after
  /// its request, a lost answer confirmed): never on a request, a refusal or a sale still waiting for its answer.
  void _saleChanged() {
    final sold = _session.state.value.sold?.receiptId;
    if (sold == null || sold == _soldSeen) return;
    _soldSeen = sold;
    if (mounted) ref.invalidate(tillStockProvider(widget.workspaceId));
  }

  /// The answer of a send is said once, then dismissed. #4958 -- the sales it sent took their goods out: the keys read the
  /// stock again.
  void _offlineChanged() {
    final report = _session.offline.value.report;
    if (report == null || identical(report, _reported)) return;
    _reported = report;
    ref.invalidate(tillStockProvider(widget.workspaceId));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showOfflineReport(context, report);
      _session.dismissOfflineReport();
    });
  }

  Future<void> _discardOffline() async {
    if (await confirmDiscardOffline(context)) {
      await _session.discardOfflineStore(decidedBy: ref.read(tillOfflineDeciderProvider));
    }
  }

  // #4962 -- unreadable offline data is repaired or dropped by a manager only (whoever lays out the tills)
  bool get _tillManager => ref.watch(tillOfflineDeciderProvider) != null;

  /// Leaving with a sale that may have been made asks first: it stays waiting, and is not to be rung up again.
  Future<void> _asked(BuildContext context) async {
    final l10n = context.l10n;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.tillLeaveTitle),
        content: Text(l10n.tillLeaveBody),
        actions: [
          TextButton(
            key: const ValueKey('till-leave-stay'),
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(l10n.tillLeaveStay),
          ),
          FilledButton(
            key: const ValueKey('till-leave-go'),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(l10n.tillLeaveGo),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _pay(TillState state, [int? note]) async {
    // #4448 a layout's suggested note pays without the cash window
    final draft = state.draft;
    if (draft == null) return;
    final given =
        note ??
        await showTillCashDialog(
          context,
          totalMinor: draft.totals.grossMinor,
          currency: draft.totals.currency,
        );
    if (given != null) await _session.payCash(given); // #4520, #4958: the sale made, the keys read the stock again
  }

  /// A tap on a key: a weighed item asks the weight first, an age-restricted one the customer's age, an item with a
  /// deposit adds it; what cannot be rung up is said, and nothing is added.
  Future<void> _ring(TillKey key, {String? typed}) async {
    final l10n = context.l10n;
    // said at the key, never at the end of the sale: the till has no way to ask the size or the colour
    if (key.hasVariants) {
      _session.reject(l10n.tillKeyVariants);
      return;
    }
    var quantity = typed ?? '1'; // #4448 a quantity typed on the layout's keypad stands for the weight too
    int? asked; // #4574 sold by price: the amount asked, whose weight the server works out again
    if (key.weighed && typed == null) {
      final weighed = await showTillWeighDialog(
        context,
        current: TillLine(
          itemId: key.id,
          name: key.name,
          quantity: '',
          unit: key.unit,
        ),
        priceMinor: key.grossMinor,
      );
      if (weighed == null) return;
      asked = weighed.askedMinor;
      final exact = tillQuantityOf(weighed.typed);
      if (exact == null) {
        _session.reject(l10n.tillWeighFirst);
        return;
      }
      quantity = exact;
    }
    final min = key.minAge;
    final known = _session.state.value.lines.any(
      (l) =>
          l.itemId == key.id && l.depositFor == null && l.ageConfirmed != null,
    );
    if (min != null && !known) {
      if (!mounted ||
          !await showTillAgeDialog(context, name: key.name, minAge: min)) {
        return;
      }
    }
    ({String itemId, String name, String unit})? deposit;
    final depositId = key.depositItemId;
    if (depositId != null) {
      final onSale =
          widget.keys.value ??
          const <TillKey>[]; // empty-ok: a deposit not on sale is refused below
      final item = onSale.where((k) => k.id == depositId).firstOrNull;
      if (item == null) {
        _session.reject(l10n.tillDepositMissing(key.name));
        return;
      }
      deposit = (itemId: item.id, name: item.name, unit: item.unit);
    }
    await _session.add(
      itemId: key.id,
      name: key.name,
      unit: key.unit,
      quantity: quantity,
      ageConfirmed: min,
      askedMinor: asked,
      deposit: deposit,
    );
  }

  Future<void> _setQuantity(int index) async {
    final l10n = context.l10n;
    final typed = await showTillQuantityDialog(
      context,
      current: _session.state.value.lines[index],
    );
    if (typed == null) return;
    final ok = await _session.setQuantity(index, typed);
    if (!ok && mounted) _session.reject(l10n.tillQuantityRefused);
  }

  /// #4436 -- a scanned code: an item rings one up, a piece's tag rings up that piece, anything else is said.
  Future<void> _scanned(String code) async {
    final l10n = context.l10n;
    final scan = widget.scan;
    if (scan == null) return;
    final TillScan found;
    try {
      found = await scan(code);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'a code scanned at the till could not be read',
        error: e,
        stackTrace: st,
      );
      _session.reject(l10n.tillFailed);
      return;
    }
    switch (found) {
      case TillScanItem(:final key):
        // rung up like its key (a weighed item asks the weight, an age-limited one the age, one with a deposit adds it);
        // an item that is not a key at the counter is said in words and nothing is added
        final atCounter =
            widget.keys.value ??
            const <TillKey>[]; // empty-ok: no key is the refusal below
        final onKey = atCounter.where((k) => k.id == key.id).firstOrNull;
        if (onKey == null) {
          _session.reject(l10n.tillNotForCounter);
        } else {
          await _ring(onKey);
        }
      case TillScanPiece(:final key, :final tag):
        await _session.addPiece(
          itemId: key.id,
          name: key.name,
          unit: key.unit,
          tag: tag,
          twice: l10n.tillPieceTwice(tag),
        );
      case TillScanLot(:final key, :final lotId, :final lotCode):
        await _session.addLot(
          itemId: key.id,
          name: key.name,
          unit: key.unit,
          lot: TillLot(id: lotId, code: lotCode, quantity: ''),
        );
      case TillScanUnknown(:final code):
        _session.reject(l10n.tillScanUnknown(code));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TillState>(
      valueListenable: _session.state,
      builder: (context, state, child) => PopScope(
        canPop: !state.unconfirmed,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_asked(context));
        },
        child: ScanScope(
          enabled: widget.scan != null,
          onScan: (code) => unawaited(_scanned(code)),
          child: child!,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final basket = _basket();
          // #4872 -- a layout with a basket cell shows the till's basket there and takes the whole room: one basket, and
          // its total and pay keys where the layout placed them
          final keys = TillKeysOrLayout(
            key: const ValueKey('till-keys-area'),
            tillId: widget.till?.id,
            items: widget.keys,
            session: _session,
            onTap: (i, typed) => unawaited(_ring(i, typed: typed)),
            onPayCash: ([note]) => unawaited(_pay(_session.state.value, note)),
            scan: widget.scan == null
                ? null
                : TillScanField(onScan: _scanned, state: _session.state),
            basket: basket,
          ); // above the keys, or in a layout's scan cell
          return ValueListenableBuilder<Set<Enum>>(
            valueListenable: ref.read(tillLaidOutProvider),
            builder: (context, laid, _) {
              if (laid.contains(TillWidgetKind.basket)) return keys;
              if (WindowClass.ofWidth(box.maxWidth).atLeast(WindowClass.medium)) {
                return Row(
                  children: [
                    Expanded(flex: 3, child: keys),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 2, child: basket),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(flex: 2, child: keys),
                  const Divider(height: 1),
                  Expanded(flex: 3, child: basket),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// The till's basket: its lines, the payment, the sale sold and the card's answer.
  Widget _basket() => ValueListenableBuilder<TillState>(
            valueListenable: _session.state,
            builder: (context, state, _) =>
                ValueListenableBuilder<TillOfflineStatus>(
                  valueListenable: _session.offline,
                  builder: (context, offline, _) => TillBasket(
                    key: const ValueKey('till-basket'),
                    state: state,
                    onQuantity: _setQuantity,
                    onRemove: (i) => unawaited(_session.remove(i)),
                    onLot: (i) => unawaited(
                      chooseTillLot(
                        context,
                        ref.read(tillLotsPortProvider),
                        _session,
                        i,
                      ),
                    ),
                    onPay: () => unawaited(_pay(state)),
                    onNext: _session.next,
                    onRetry: () => unawaited(_session.retry()),
                    onAskApproval: switch (ref.watch(
                      tillDiscountApprovalPortProvider,
                    )) {
                      final a? => () => unawaited(
                        askTillDiscountApproval(context, _session, a),
                      ),
                      null => null,
                    },
                    onConfirm: () => unawaited(_session.confirmSale()),
                    offline: offline,
                    onSendOffline: () =>
                        unawaited(_session.reconnect(force: true)),
                    onDiscardOffline: _tillManager ? () => unawaited(_discardOffline()) : null,
                    onRepairOffline: _tillManager
                        ? () => unawaited(_session.repairOfflineStore(decidedBy: ref.read(tillOfflineDeciderProvider)))
                        : null,
                    onReadOfflineAgain: () => unawaited(_session.readOfflineStoreAgain()),
                    onCard: () => unawaited(_session.payCard()), // #4958 the stock moves on the accepted sale, not the request
                    onCardAnswer: (outcome) =>
                        unawaited(_session.cardAnswer(outcome)),
                    onReceipt: (id) => unawaited(
                      showCounterReceiptSheet(
                        context,
                        workspaceId: widget.workspaceId,
                        receiptId: id,
                      ),
                    ),
                    receiptOffer: widget.till?.receiptOffer,
                    drawerTransport: widget.till?.drawerTransport,
                    note: TillNoteControl(session: _session), // #4583
                    customer:
                        _session.customer.value?.name ??
                        '', // #4583 the receipt names the sale's customer
                  ),
                ),
          );
}
