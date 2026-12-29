// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One till of the cash drawer page as a card: its name, its state in words on a tint, the cash its open
// session should hold (to someone the server gives it to), what needs a look (the offline sales refused or
// never received), the one act that is next (open it, or count and close it) with cash paid in or out beside
// it, and its menu (edit, lay out). The card fills the width it is given: the page decides how many stand
// side by side.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show Currencies, tillCashValues;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_drawer_rules.dart';
import '../../domain/till_offline_queue.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart' show suppliersProvider;
import '../../providers/till_bills_providers.dart' show tillBillsOfferedProvider;
import '../../providers/till_drawer_providers.dart';
import '../../providers/till_layout_providers.dart';
import '../../providers/till_providers.dart';
import 'cash_entry_sheet.dart';
import 'close_sheet.dart';
import 'offline_review.dart';
import 'open_sheet.dart';
import 'till_act.dart';
import 'till_bill_words.dart';
import 'till_edit_sheet.dart';

/// The card of [till]. [canManage] is whether the person may edit tills (the sites' managers).
///
/// The page lays its cards out anew when its window is turned, so what follows a sheet (the figures of the close, the word
/// that cash was recorded) is shown on the navigator that stood under the sheet, not on the card that asked.
class TillCard extends ConsumerWidget {
  const TillCard({
    super.key,
    required this.workspaceId,
    required this.currency,
    required this.till,
    required this.canManage,
    required this.drawerTransports,
  });

  final String workspaceId;
  final String currency;
  final DrawerTill till;
  final bool canManage;
  final List<TillDrawerTransport> drawerTransports;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    if (!context.mounted) return;
    await showOpenTillSheet(
      context,
      ref.read(tillDrawerCommandsProvider(workspaceId)),
      till: till,
      currency: currency,
      byDenomination: settings.byDenomination,
    );
  }

  Future<void> _entry(
    BuildContext context,
    WidgetRef ref,
    DrawerSession session,
  ) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    final reasons = await ref.read(cashReasonsProvider(workspaceId).future);
    final purchases = await _purchasesToName(ref);
    if (!context.mounted) return;
    final input = CashEntryInput(
      session: session,
      currency: currency,
      settings: settings,
      reasons: reasons,
      purchases: purchases,
    );
    final host = Navigator.of(context, rootNavigator: true);
    final offered = ref.read(tillBillsOfferedProvider);
    final made = await showCashEntrySheet(
      context,
      ref.read(tillDrawerCommandsProvider(workspaceId)),
      input,
    );
    if (made != null && host.mounted) {
      sayDrawerEntry(host.context, made, currency: currency, offered: offered);
    }
  }

  /// The purchases a paid-out may name: none where the business keeps no purchases or they could not be
  /// read, a refusal where this person may neither see the finances nor manage purchases (the server's
  /// read rule).
  Future<PaidOutPurchases> _purchasesToName(WidgetRef ref) async {
    switch (ref.read(mayReadPurchasesProvider)) {
      case null:
        return const PaidOutPurchases.off();
      case false:
        return const PaidOutPurchases.notReadable();
      case true:
        break;
    }
    try {
      final purchases = await ref.read(purchasesProvider(workspaceId).future);
      return PaidOutPurchases.of(purchases, currency, supplierNames: await _supplierNames(ref));
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'the purchases a paid-out may name were not read',
        error: e,
        stackTrace: st,
      );
      return const PaidOutPurchases.off();
    }
  }

  /// #4632 -- the suppliers' names, how the cashier knows a purchase; none when they cannot be read (the reference stays).
  Future<Map<String, String>> _supplierNames(WidgetRef ref) async {
    try {
      return {for (final s in await ref.read(suppliersProvider(workspaceId).future)) s.id: s.name};
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the suppliers a paid-out names were not read', error: e, stackTrace: st);
      return const {};
    }
  }

  Future<void> _close(
    BuildContext context,
    WidgetRef ref,
    DrawerSession session,
  ) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    final expected = await ref.refresh(
      drawerExpectedProvider((workspaceId: workspaceId, sessionId: session.id))
          .future,
    );
    final reasons = await ref.read(cashReasonsProvider(workspaceId).future);
    final offline = ref.read(tillOfflineEnabledProvider)
        ? ref.read(tillOfflineQueueProvider((workspaceId: workspaceId, tillId: till.id)))
        : null;
    final unsent = await _unsentOf(offline, session.id);
    if (!context.mounted) return;
    final host = Navigator.of(context, rootNavigator: true);
    final closed = await showCloseTillSheet(
      context,
      ref.read(tillDrawerCommandsProvider(workspaceId)),
      CloseSheetInput(
        session: session,
        tillName: till.name,
        currency: currency,
        byDenomination: settings.byDenomination,
        expected: expected,
        values: tillCashValues(currency, till.denominations),
        reasons: reasons,
        unsent: unsent,
        mayCloseAnyway: canManage,
        sendUnsent: offline == null
            ? null
            : (ref) async {
                await offline.sync(
                  ref.read(tillOfflinePortProvider),
                  workspaceId: workspaceId,
                  minorDigits: Currencies.minorDigits(currency),
                );
                final again = await ref.refresh(
                  drawerExpectedProvider((workspaceId: workspaceId, sessionId: session.id))
                      .future,
                );
                return (expected: again, unsent: await _unsentOf(offline, session.id));
              },
      ),
    );
    if (closed != null && host.mounted) {
      await showDrawerClosedDialog(host.context, closed, currency: currency);
    }
  }

  /// #4961 -- what this device sold offline in [sessionId] and has not sent; not known when its offline state cannot be read.
  static Future<UnsentCash> _unsentOf(TillOfflineQueue? queue, String sessionId) async {
    if (queue == null) return const UnsentCash();
    try {
      await queue.load();
    } on OfflineStoreUnreadable catch (e, st) {
      TraceLogger.instance.warn('money', 'the offline sales of the device are not known at the close', error: e, stackTrace: st);
      return const UnsentCash(unreadable: true);
    }
    final waiting = queue.waitingIn(sessionId);
    return UnsentCash(count: waiting.count, minor: waiting.minor);
  }

  /// The menu names an entry `<prefix>-<id>`: the id of the entry whose whole key is [key], so the key
  /// a test and the recorder know stands written in one piece.
  static String _menuId(String key) => key.substring(_menuPrefix.length + 1);

  /// The card's menu: the till's lay-out for whom may lay out tills, its editor for whom manages them.
  List<RowAction> _menu(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return [
      if (canManage)
        RowAction(
          id: _menuId('drawer-edit-${till.id}'),
          label: l10n.tillDrawerEditTill,
          icon: Icons.edit_outlined,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () => showTillEditSheet(
            context,
            ref.read(tillDrawerCommandsProvider(workspaceId)),
            till: till,
            currency: currency,
            drawers: drawerTransports,
            offerSellingPlace: ref.read(tillSellingPlaceOfferedProvider),
          ),
        ),
      if (ref.watch(mayLayOutTillsProvider))
        RowAction(
          id: _menuId('drawer-layout-${till.id}'),
          label: l10n.tillLayoutEdit,
          icon: Icons.dashboard_customize_outlined,
          // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
          onSelected: () =>
              context.push(Routes.tillLayoutOf(till.id, till.name)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = appFormatOf(context).moneyIn(currency);
    final session = till.session;
    final (state, tone) = !till.active
        ? (l10n.tillDrawerStateOff, StatusTone.neutral)
        : session == null
        ? (l10n.tillDrawerStateClosed, StatusTone.neutral)
        : (
            l10n.tillDrawerStateOpen(money.formatMinor(session.floatMinor)),
            StatusTone.ok,
          );
    final head = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(till.name, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          StatusChip(
            key: ValueKey('drawer-state-${till.id}'),
            label: state,
            tone: tone,
            whole: true,
          ),
        ],
      ),
    );
    final menu = _menu(context, ref);
    // Where the page's own main action is the one filled button (a phone), the card's next act is tonal.
    final compact = WindowClass.of(context) == WindowClass.compact;
    Widget next(String key, String label, VoidCallback onPressed) => compact
        ? FilledButton.tonal(
            key: ValueKey(key),
            onPressed: onPressed,
            child: Text(label),
          )
        : FilledButton(
            key: ValueKey(key),
            onPressed: onPressed,
            child: Text(label),
          );
    return Card(
      key: ValueKey('drawer-till-${till.id}'),
      margin: EdgeInsets.zero,
      // Tab finishes one till before it goes to the next.
      child: FocusTraversalGroup(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (menu.isEmpty)
                head
              else
                RowMenu(
                  keyPrefix: _menuPrefix,
                  buttonKey: ValueKey('drawer-menu-${till.id}'),
                  fullTarget: true,
                  actions: menu,
                  child: head,
                ),
              if (session != null)
                _Expected(
                  workspaceId: workspaceId,
                  sessionId: session.id,
                  currency: currency,
                ),
              // the sales recorded offline that the server refused or never received
              if (session != null)
                TillOfflineReview(
                  workspaceId: workspaceId,
                  sessionId: session.id,
                ),
              const FormGap(),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (session == null && till.active)
                    next(
                      'drawer-open-${till.id}',
                      l10n.tillDrawerOpenAction,
                      () => runTillAct(context, 'open-${till.id}', () => _open(context, ref)),
                    ),
                  if (session != null) ...[
                    next(
                      'drawer-close-${till.id}',
                      l10n.tillDrawerCloseAction,
                      () => runTillAct(context, 'close-${till.id}', () => _close(context, ref, session)),
                    ),
                    OutlinedButton(
                      key: ValueKey('drawer-entry-${till.id}'),
                      onPressed: () => runTillAct(context, 'entry-${till.id}', () => _entry(context, ref, session)),
                      child: Text(l10n.tillDrawerCashAction),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What every key of a card's menu starts with.
const String _menuPrefix = 'drawer';

/// What the open session should hold, as the card's figure, when the server gives it; the words that it
/// comes after the count, when not.
class _Expected extends ConsumerWidget {
  const _Expected({
    required this.workspaceId,
    required this.sessionId,
    required this.currency,
  });

  final String workspaceId;
  final String sessionId;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = appFormatOf(context).moneyIn(currency);
    final read = drawerExpectedProvider((workspaceId: workspaceId, sessionId: sessionId));
    // #4628 -- loading, failure with Try again and the answer are three pictures
    return AsyncReadBody.part(
          value: ref.watch(read),
          retryKey: ValueKey('drawer-expected-retry-$sessionId'),
          onRetry: () => ref.invalidate(read),
          data: (cash) => Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: cash == null
                ? Text(
                    l10n.tillDrawerExpectedHidden,
                    key: ValueKey('drawer-hidden-$sessionId'),
                  )
                : Text(
                    l10n.tillDrawerExpected(
                      money.formatMinor(cash.expectedMinor),
                    ),
                    key: ValueKey('drawer-expected-$sessionId'),
                    style: theme.textTheme.titleLarge,
                  ),
          ),
        );
  }
}
