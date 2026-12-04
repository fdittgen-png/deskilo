// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 (CS5) -- the cash drawer of the tills: every till with its state, the session open on it (its float and, to
// someone who may see it, the cash it should hold), the doors to open it, to record cash paid in or out, and to count and
// close it. The expected cash is the server's: while the drawer is counted blind the counter is not given it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show tillCashValues;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_drawer_rules.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/till_drawer_providers.dart';
import '../../providers/till_layout_providers.dart';
import '../../providers/till_providers.dart';
import '../screens/till_board_cashier.dart';
import 'cash_entry_sheet.dart';
import 'close_sheet.dart';
import 'drawer_text.dart';
import 'offline_review.dart';
import 'open_sheet.dart';
import 'terminal_console.dart';
import 'till_edit_sheet.dart';
import 'tse_connection_sheet.dart';

/// The drawer screen. [canManage] is whether the person may add and edit tills (the sites' managers).
class TillDrawerScreen extends ConsumerWidget {
  const TillDrawerScreen({super.key, required this.workspaceId, required this.currency, required this.canManage, this.canCloseDay = false, this.showBoards = false, this.drawerTransports = const [TillDrawerTransport.none], this.showTse = false, this.ownsTse = false, this.showJournal = false});

  /// The open business; null while it is being read.
  final String? workspaceId;
  final String currency;
  final bool canManage;

  /// Whether the person may see the finances, and so close the day.
  final bool canCloseDay;

  /// #4517 -- whether the till boards are listed for the person to sell on: where till boards are on, to whom may sell.
  final bool showBoards;

  /// #4368 -- what a till's sheet offers to open its cash drawer, by the business's features.
  final List<TillDrawerTransport> drawerTransports;

  /// #4369 -- whether the business's TSE connection is shown (Germany, to whom manages the sites), and whether the
  /// person connects it (the owner).
  final bool showTse;
  final bool ownsTse;

  /// #4371 -- the French till journal: its closes and archives, for whoever sees the finances where it is on.
  final bool showJournal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = this.workspaceId;
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.tillDrawerTitle),
        actions: [
          if (canCloseDay)
            TextButton(key: const ValueKey('drawer-day-close'), onPressed: () => context.push('/till/day'), child: Text(l10n.tillDayTitle)),
          if (showJournal)
            TextButton(key: const ValueKey('drawer-journal'), onPressed: () => context.push(Routes.tillJournal), child: Text(l10n.featureCounterIscaFrTitle)),
          if (showTse && workspaceId != null)
            TextButton(key: const ValueKey('drawer-tse'), onPressed: () => _openTse(context, ref, workspaceId), child: Text(l10n.tillTseConnectionTitle)),
          HelpDot(l10n.tillDrawerTitle, anchor: HelpAnchor.moneyTillDrawer)],
      ),
      floatingActionButton: canManage && workspaceId != null
          ? FloatingActionButton.extended(
              key: const ValueKey('drawer-add-till'),
              onPressed: () => showTillEditSheet(context, ref.read(tillDrawerCommandsProvider(workspaceId))),
              icon: const Icon(Icons.add),
              label: Text(l10n.tillDrawerAddTill),
            )
          : null,
      body: workspaceId == null ? const LoadingView() : _Tills(workspaceId: workspaceId, currency: currency, canManage: canManage, showBoards: showBoards, drawerTransports: drawerTransports),
    );
  }

  /// #4369 -- the TSE connection: its status, and for the owner the sheet that connects it.
  Future<void> _openTse(BuildContext context, WidgetRef ref, String workspaceId) async {
    final port = ref.read(tseConnectionPortProvider);
    final status = await ref.read(tseStatusProvider(workspaceId).future);
    if (!context.mounted) return;
    final connected = await showTseConnectionSheet(
      context,
      status: status,
      connect: ownsTse ? (tssId, environment, secrets) => port.connect(workspaceId, tssId: tssId, environment: environment, secrets: secrets) : null,
    );
    if (connected) ref.invalidate(tseStatusProvider(workspaceId));
  }
}

class _Tills extends ConsumerWidget {
  const _Tills({required this.workspaceId, required this.currency, required this.canManage, required this.showBoards, required this.drawerTransports});

  final String workspaceId;
  final String currency;
  final bool canManage;
  final bool showBoards;
  final List<TillDrawerTransport> drawerTransports;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody(
          value: ref.watch(tillDrawerProvider(workspaceId)),
          refusal: (e) => drawerRefusalWords(l10n, e),
          retryKey: const ValueKey('drawer-retry'),
          onRetry: () => ref.invalidate(tillDrawerProvider(workspaceId)),
          // the terminal console first: a terminal rings up a sale with or without a till set up here
          data: (tills) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, kFabSafeBottom),
                children: [
                  TerminalConsole(workspaceId: workspaceId),
                  if (showBoards) TillBoardCashierCard(workspaceId: workspaceId),
                  if (tills.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        canManage ? l10n.tillDrawerNoTills : l10n.tillDrawerNoTillsPerson,
                        key: const ValueKey('drawer-no-tills'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  for (final t in tills) _TillCard(workspaceId: workspaceId, currency: currency, till: t, canManage: canManage, drawerTransports: drawerTransports),
                ],
              ),
            ),
          ),
        );
  }
}

class _TillCard extends ConsumerWidget {
  const _TillCard({required this.workspaceId, required this.currency, required this.till, required this.canManage, required this.drawerTransports});

  final String workspaceId;
  final String currency;
  final DrawerTill till;
  final bool canManage;
  final List<TillDrawerTransport> drawerTransports;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    if (!context.mounted) return;
    await showOpenTillSheet(context, ref.read(tillDrawerCommandsProvider(workspaceId)), till: till, currency: currency, byDenomination: settings.byDenomination);
  }

  Future<void> _entry(BuildContext context, WidgetRef ref, DrawerSession session) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    final reasons = await ref.read(cashReasonsProvider(workspaceId).future);
    final purchases = await _purchasesToName(ref);
    if (!context.mounted) return;
    final input = CashEntryInput(session: session, currency: currency, settings: settings, reasons: reasons, purchases: purchases);
    final done = await showCashEntrySheet(context, ref.read(tillDrawerCommandsProvider(workspaceId)), input);
    if (done && context.mounted) AppSnack.success(context, context.l10n.tillDrawerEntryDone);
  }

  /// #4367 -- the purchases a paid-out may name: none where the business keeps no purchases or they could not be read, a
  /// refusal where this person may neither see the finances nor manage purchases (the server's read rule, 0461).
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
      return PaidOutPurchases.of(await ref.read(purchasesProvider(workspaceId).future), currency);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the purchases a paid-out may name were not read', error: e, stackTrace: st);
      return const PaidOutPurchases.off();
    }
  }

  Future<void> _close(BuildContext context, WidgetRef ref, DrawerSession session) async {
    final settings = await ref.read(drawerSettingsProvider.future);
    final expected = await ref.refresh(drawerExpectedProvider((workspaceId: workspaceId, sessionId: session.id)).future);
    final reasons = await ref.read(cashReasonsProvider(workspaceId).future);
    if (!context.mounted) return;
    final closed = await showCloseTillSheet(
      context,
      ref.read(tillDrawerCommandsProvider(workspaceId)),
      CloseSheetInput(session: session, tillName: till.name, currency: currency, byDenomination: settings.byDenomination, expected: expected, values: tillCashValues(currency, till.denominations), reasons: reasons),
    );
    if (closed != null && context.mounted) await showDrawerClosedDialog(context, closed, currency: currency);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currency);
    final session = till.session;
    final state = !till.active
        ? l10n.tillDrawerStateOff
        : session == null
        ? l10n.tillDrawerStateClosed
        : l10n.tillDrawerStateOpen(money.formatMinor(session.floatMinor));
    return Card(
      key: ValueKey('drawer-till-${till.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(till.name, style: Theme.of(context).textTheme.titleMedium)),
                if (ref.watch(mayLayOutTillsProvider))
                  IconButton(
                    key: ValueKey('drawer-layout-${till.id}'),
                    tooltip: l10n.tillLayoutEdit,
                    icon: const Icon(Icons.dashboard_customize_outlined),
                    onPressed: () => context.push(Routes.tillLayoutOf(till.id, till.name)),
                  ),
                if (canManage)
                  IconButton(
                    key: ValueKey('drawer-edit-${till.id}'),
                    tooltip: l10n.tillDrawerEditTill,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showTillEditSheet(
                      context,
                      ref.read(tillDrawerCommandsProvider(workspaceId)),
                      till: till,
                      currency: currency,
                      drawers: drawerTransports,
                    ),
                  ),
              ],
            ),
            Text(state, key: ValueKey('drawer-state-${till.id}')),
            if (session != null) _Expected(workspaceId: workspaceId, sessionId: session.id, currency: currency),
            // #4373 -- the sales recorded offline that the server refused or never received
            if (session != null) TillOfflineReview(workspaceId: workspaceId, sessionId: session.id),
            const FormGap(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (session == null && till.active)
                  FilledButton(key: ValueKey('drawer-open-${till.id}'), onPressed: () => _open(context, ref), child: Text(l10n.tillDrawerOpenAction)),
                if (session != null) ...[
                  OutlinedButton(key: ValueKey('drawer-entry-${till.id}'), onPressed: () => _entry(context, ref, session), child: Text(l10n.tillDrawerCashAction)),
                  FilledButton(key: ValueKey('drawer-close-${till.id}'), onPressed: () => _close(context, ref, session), child: Text(l10n.tillDrawerCloseAction)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What the open session should hold, when the server gives it; the words that it comes after the count, when not.
class _Expected extends ConsumerWidget {
  const _Expected({required this.workspaceId, required this.sessionId, required this.currency});

  final String workspaceId;
  final String sessionId;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currency);
    return ref
        .watch(drawerExpectedProvider((workspaceId: workspaceId, sessionId: sessionId)))
        .when(
          loading: () => const SizedBox.shrink(),
          error: (e, _) => Text(drawerProblemText(l10n, e)),
          data: (cash) => cash == null
              ? Text(l10n.tillDrawerExpectedHidden, key: ValueKey('drawer-hidden-$sessionId'))
              : Text(l10n.tillDrawerExpected(money.formatMinor(cash.expectedMinor)), key: ValueKey('drawer-expected-$sessionId')),
        );
  }
}
