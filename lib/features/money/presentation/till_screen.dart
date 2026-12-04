// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 (CS4) -- the till: a full-screen basket served in seconds. The items are keys; a tap rings one up (a second tap
// one more); a line's quantity is an exact decimal typed on it; the server prices the basket and makes the sale in one
// command. Where the country does not allow the counter yet, the till says which operation and offers nothing: nothing
// is numbered and nothing is taken.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/scan/scan_scope.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/counter_till.dart';
import '../domain/till_drawer.dart';
import '../domain/till_quantity.dart';
import '../providers/till_drawer_providers.dart';
import '../providers/till_providers.dart';
import 'counter_readiness_panel.dart';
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
import 'till_session.dart';
import 'till_text.dart';
import 'till_weigh_dialog.dart';

/// What a code scanned at the till rings up, as the route reads it from the stock (#4436).
typedef TillScanReader = Future<TillScan> Function(String code);

/// The till. [keys] are the items it offers, read by the route from the stock: the till does not know the stock.
class TillScreen extends ConsumerWidget {
  const TillScreen({super.key, required this.workspaceId, required this.keys, this.scan, this.currency = ''});

  /// The open business; null while it is being read.
  final String? workspaceId;
  final AsyncValue<List<TillKey>> keys;

  /// #4436 -- reads a scanned code (an item, or one piece by its tag); null where the business uses no scanner.
  final TillScanReader? scan;

  /// #4373 -- the business's currency: the digits of its minor unit, for the offline sales.
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = this.workspaceId;
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(context.l10n.tillTitle),
        actions: [
          // #4185 -- the receipts the till made: share, correct, give back, take back, settle a card
          IconButton(
            key: const ValueKey('till-receipts'),
            tooltip: context.l10n.counterSaleOpenReceipts,
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => context.push(Routes.tillReceipts),
          ),
          if (workspaceId != null)
            IconButton(
              key: const ValueKey('till-readiness'),
              tooltip: context.l10n.tillReadinessOpen,
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: () => unawaited(showCounterReadinessSheet(context, workspaceId: workspaceId)),
            ),
          HelpDot(context.l10n.tillTitle, anchor: HelpAnchor.moneyTill),
        ],
      ),
      body: workspaceId == null ? const LoadingView() : _Readiness(workspaceId: workspaceId, keys: keys, scan: scan, currency: currency),
    );
  }
}

/// The till opens only where the country's operations are supported.
class _Readiness extends ConsumerWidget {
  const _Readiness({required this.workspaceId, required this.keys, this.scan, required this.currency});

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ref
        .watch(tillReadinessProvider(workspaceId))
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => _Notice(
            text: tillProblemText(l10n, e),
            onRetry: () => ref.invalidate(tillReadinessProvider(workspaceId)),
          ),
          data: (readiness) => readiness.ready
              ? _SessionGate(workspaceId: workspaceId, keys: keys, scan: scan, currency: currency)
              : _Notice(
                  key: const ValueKey('till-not-ready'),
                  text: readiness.unknownCountry
                      ? l10n.tillReadinessUnknownCountry(readiness.country)
                      : l10n.tillNotReady(
                          [for (final o in readiness.blocking) tillOperationName(l10n, o)].join(', '),
                        ),
                  hint: l10n.tillNotReadyHint,
                  detail: readiness.unknownCountry ? null : CounterReadinessPanel(readiness: readiness),
                ),
        );
  }
}

/// #4367 -- a business that runs till sessions sells only on a till with an open session: the open tills are read, the one
/// that sells is chosen (the only one open, or the cashier's pick), and with none open the till offers to open one. A
/// business that does not run them sells as before, on no till.
class _SessionGate extends ConsumerWidget {
  const _SessionGate({required this.workspaceId, required this.keys, this.scan, required this.currency});

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sessions = ref.watch(tillSessionsEnabledProvider);
    if (!sessions) return _Till(key: ValueKey('till-$workspaceId'), workspaceId: workspaceId, keys: keys, scan: scan, currency: currency);
    return ref
        .watch(tillDrawerProvider(workspaceId))
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => _Notice(text: tillProblemText(l10n, e), onRetry: () => ref.invalidate(tillDrawerProvider(workspaceId))),
          data: (tills) {
            final open = [for (final t in tills) if (t.isOpen && t.active) t];
            if (open.isEmpty) return _OpenFirst(workspaceId: workspaceId);
            final session = ref.read(tillSessionProvider(workspaceId));
            return ValueListenableBuilder<String?>(
              valueListenable: session.chosenTill,
              builder: (context, chosen, _) {
                final till = open.where((t) => t.id == chosen).firstOrNull ?? (open.length == 1 ? open.first : null);
                if (till == null) return _ChooseTill(tills: open, onPick: (t) => session.chosenTill.value = t.id);
                return _Till(key: ValueKey('till-$workspaceId-${till.id}'), workspaceId: workspaceId, keys: keys, till: till, scan: scan, currency: currency);
              },
            );
          },
        );
  }
}

/// No till is open: the till says so and goes to the drawer to open one.
class _OpenFirst extends ConsumerWidget {
  const _OpenFirst({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Center(
      key: const ValueKey('till-open-first'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.tillDrawerOpenFirstTitle, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const FormGap(),
            Text(l10n.tillDrawerOpenFirstBody, textAlign: TextAlign.center),
            const FormGap(),
            FilledButton(
              key: const ValueKey('till-open-the-till'),
              onPressed: () async {
                await context.push('/till/drawer');
                ref.invalidate(tillDrawerProvider(workspaceId));
              },
              child: Text(l10n.tillDrawerOpenAction),
            ),
          ],
        ),
      ),
    );
  }
}

/// Several tills are open: the cashier says which one this sale is made on.
class _ChooseTill extends StatelessWidget {
  const _ChooseTill({required this.tills, required this.onPick});

  final List<DrawerTill> tills;
  final void Function(DrawerTill) onPick;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('till-choose'),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l10n.tillDrawerChoose, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          const FormGap(),
          for (final t in tills)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: FilledButton.tonal(key: ValueKey('till-choose-${t.id}'), onPressed: () => onPick(t), child: Text(t.name)),
            ),
        ],
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, this.hint, this.onRetry, this.detail});

  final String text;
  final String? hint;
  final VoidCallback? onRetry;

  /// #4184 -- what stands behind the notice: the readiness of every operation, with its evidence.
  final Widget? detail;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          if (hint != null) ...[const FormGap(), Text(hint!, textAlign: TextAlign.center)],
          if (detail != null) ...[const FormGap(), detail!],
          if (onRetry != null) ...[
            const FormGap(),
            FilledButton(key: const ValueKey('till-retry'), onPressed: onRetry, child: Text(context.l10n.tillRetry)),
          ],
        ],
      ),
      ),
    ),
  );
}

class _Till extends ConsumerStatefulWidget {
  const _Till({super.key, required this.workspaceId, required this.keys, this.till, this.scan, required this.currency});

  final String workspaceId;
  final AsyncValue<List<TillKey>> keys;
  final TillScanReader? scan;
  final String currency;

  /// The till this sale is made on; null for a business that does not run till sessions.
  final DrawerTill? till;

  @override
  ConsumerState<_Till> createState() => _TillState();
}

class _TillState extends ConsumerState<_Till> {
  late final TillSession _session = ref.read(tillSessionProvider(widget.workspaceId))..tillId = widget.till?.id;
  OfflineReport? _reported;

  @override
  void initState() {
    super.initState();
    _configureOffline();
    _session.offline.addListener(_offlineChanged);
    _cachePrices();
  }

  @override
  void didUpdateWidget(_Till old) {
    super.didUpdateWidget(old);
    if (old.keys != widget.keys) _cachePrices();
  }

  @override
  void dispose() {
    _session.offline.removeListener(_offlineChanged);
    _session.leave();
    super.dispose();
  }

  /// #4373 -- the till sells offline when the business has it on and a session is open on the till being used.
  void _configureOffline() {
    final session = widget.till?.session;
    if (session == null || !ref.read(tillOfflineEnabledProvider)) {
      _session.configureOffline(null);
      return;
    }
    _session.configureOffline(
      TillOfflineKit(
        queue: ref.read(tillOfflineQueueProvider(widget.workspaceId)),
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

  /// The answer of a send is said once, then dismissed.
  void _offlineChanged() {
    final report = _session.offline.value.report;
    if (report == null || identical(report, _reported)) return;
    _reported = report;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showOfflineReport(context, report);
      _session.dismissOfflineReport();
    });
  }

  Future<void> _discardOffline() async {
    if (await confirmDiscardOffline(context)) await _session.discardOfflineStore();
  }

  /// Leaving with a sale that may have been made asks first: it stays waiting, and is not to be rung up again.
  Future<void> _asked(BuildContext context) async {
    final l10n = context.l10n;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.tillLeaveTitle),
        content: Text(l10n.tillLeaveBody),
        actions: [
          TextButton(key: const ValueKey('till-leave-stay'), onPressed: () => Navigator.of(c).pop(false), child: Text(l10n.tillLeaveStay)),
          FilledButton(key: const ValueKey('till-leave-go'), onPressed: () => Navigator.of(c).pop(true), child: Text(l10n.tillLeaveGo)),
        ],
      ),
    );
    if (go == true && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _pay(TillState state, [int? note]) async { // #4448 a layout's suggested note pays without the cash window
    final draft = state.draft;
    if (draft == null) return;
    final given = note ?? await showTillCashDialog(context, totalMinor: draft.totals.grossMinor, currency: draft.totals.currency);
    if (given != null) await _session.payCash(given);
    if (mounted) ref.invalidate(tillStockProvider(widget.workspaceId)); // #4520 a sale took goods out: the keys read the stock again
  }

  /// A tap on a key: a weighed item asks the weight first, an age-restricted one the customer's age, an item with a
  /// deposit adds it; what cannot be rung up is said, and nothing is added.
  Future<void> _ring(TillKey key, {String? typed}) async {
    final l10n = context.l10n;
    var quantity = typed ?? '1';   // #4448 a quantity typed on the layout's keypad stands for the weight too
    int? asked;   // #4574 sold by price: the amount asked, whose weight the server works out again
    if (key.weighed && typed == null) {
      final weighed = await showTillWeighDialog(context, current: TillLine(itemId: key.id, name: key.name, quantity: '', unit: key.unit), priceMinor: key.grossMinor);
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
    final known = _session.state.value.lines.any((l) => l.itemId == key.id && l.depositFor == null && l.ageConfirmed != null);
    if (min != null && !known) {
      if (!mounted || !await showTillAgeDialog(context, name: key.name, minAge: min)) return;
    }
    ({String itemId, String name, String unit})? deposit;
    final depositId = key.depositItemId;
    if (depositId != null) {
      final item = (widget.keys.value ?? const <TillKey>[]).where((k) => k.id == depositId).firstOrNull; // empty-ok: a deposit not on sale is refused below
      if (item == null) {
        _session.reject(l10n.tillDepositMissing(key.name));
        return;
      }
      deposit = (itemId: item.id, name: item.name, unit: item.unit);
    }
    await _session.add(itemId: key.id, name: key.name, unit: key.unit, quantity: quantity, ageConfirmed: min, askedMinor: asked, deposit: deposit);
  }

  Future<void> _setQuantity(int index) async {
    final l10n = context.l10n;
    final typed = await showTillQuantityDialog(context, current: _session.state.value.lines[index]);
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
      TraceLogger.instance.warn('money', 'a code scanned at the till could not be read', error: e, stackTrace: st);
      _session.reject(l10n.tillFailed);
      return;
    }
    switch (found) {
      case TillScanItem(:final key):
        // rung up like its key (a weighed item asks the weight, an age-limited one the age, one with a deposit adds it);
        // an item that is not a key at the counter is said in words and nothing is added
        final onKey = (widget.keys.value ?? const <TillKey>[]).where((k) => k.id == key.id).firstOrNull; // empty-ok: no key is the refusal below
        if (onKey == null) {
          _session.reject(l10n.tillNotForCounter);
        } else {
          await _ring(onKey);
        }
      case TillScanPiece(:final key, :final tag):
        await _session.addPiece(itemId: key.id, name: key.name, unit: key.unit, tag: tag, twice: l10n.tillPieceTwice(tag));
      case TillScanLot(:final key, :final lotId, :final lotCode):
        await _session.addLot(itemId: key.id, name: key.name, unit: key.unit, lot: TillLot(id: lotId, code: lotCode, quantity: ''));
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
        child: ScanScope(enabled: widget.scan != null, onScan: (code) => unawaited(_scanned(code)), child: child!),
      ),
      child: LayoutBuilder(
      builder: (context, box) {
        final keys = TillKeysOrLayout(key: const ValueKey('till-keys-area'), tillId: widget.till?.id, items: widget.keys, session: _session, onTap: (i, typed) => unawaited(_ring(i, typed: typed)), onPayCash: ([note]) => unawaited(_pay(_session.state.value, note)),
          scan: widget.scan == null ? null : TillScanField(onScan: _scanned, state: _session.state)); // above the keys, or in a layout's scan cell
        final basket = ValueListenableBuilder<TillState>(
          valueListenable: _session.state,
          builder: (context, state, _) => ValueListenableBuilder<TillOfflineStatus>(
            valueListenable: _session.offline,
            builder: (context, offline, _) => TillBasket(
              key: const ValueKey('till-basket'),
              state: state,
              onQuantity: _setQuantity,
              onRemove: (i) => unawaited(_session.remove(i)), onLot: (i) => unawaited(chooseTillLot(context, ref.read(tillLotsPortProvider), _session, i)),
              onPay: () => unawaited(_pay(state)),
              onNext: _session.next,
              onRetry: () => unawaited(_session.retry()), onAskApproval: switch (ref.watch(tillDiscountApprovalPortProvider)) { final a? => () => unawaited(askTillDiscountApproval(context, _session, a)), null => null },
              onConfirm: () => unawaited(_session.confirmSale()),
              offline: offline,
              onSendOffline: () => unawaited(_session.reconnect(force: true)),
              onDiscardOffline: () => unawaited(_discardOffline()),
              onCard: () => unawaited(_session.payCard().then((_) => mounted ? ref.invalidate(tillStockProvider(widget.workspaceId)) : null)),
              onCardAnswer: (outcome) => unawaited(_session.cardAnswer(outcome)),
              onReceipt: (id) => unawaited(showCounterReceiptSheet(context, workspaceId: widget.workspaceId, receiptId: id)), receiptOffer: widget.till?.receiptOffer, drawerTransport: widget.till?.drawerTransport,
              note: TillNoteControl(session: _session), // #4583
              customer: _session.customer.value?.name ?? '', // #4583 the receipt names the sale's customer
            ),
          ),
        );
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
    ),
    );
  }
}
