// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 (CS5) -- the cash drawer of the tills: every till as a card (till_card.dart) with its state, the session open on
// it and the doors to open it, to record cash paid in or out, and to count and close it. The cards stand in a grid, two
// and three side by side where the page has the room, with the terminal console and the till boards in a column beside
// them; in one column on a phone. Adding a till is the page's main action; the day close, the journal and the TSE are
// doors of its bar, in one menu where the bar has no room for them worded.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/app_info.dart' show appVersionProvider;
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_drawer.dart';
import '../../providers/till_drawer_providers.dart';
import '../screens/till_board_cashier.dart';
import 'drawer_text.dart';
import 'dsfinvk_export_sheet.dart';
import 'terminal_console.dart';
import 'till_act.dart';
import 'till_card.dart';
import 'till_edit_sheet.dart';
import 'tse_connection_sheet.dart';

/// The drawer screen. [canManage] is whether the person may add and edit tills (the sites' managers).
class TillDrawerScreen extends ConsumerWidget {
  const TillDrawerScreen({super.key, required this.workspaceId, required this.currency, required this.canManage, this.canCloseDay = false, this.showBoards = false, this.drawerTransports = const [TillDrawerTransport.none], this.showTse = false, this.ownsTse = false, this.showFiscalExport = false, this.showJournal = false, this.showConsole = false});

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

  /// #4370 -- the DSFinV-K export and the registration sheet, to whom may export where the German TSE is on.
  final bool showFiscalExport;
  final bool ownsTse;

  /// #4371 -- the French till journal: its closes and archives, for whoever sees the finances where it is on.
  final bool showJournal;

  /// #4627 -- the console of what a till board rings up, where the business uses till boards.
  final bool showConsole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = this.workspaceId;
    final window = WindowClass.of(context);
    final doors = <_Door>[
      if (canCloseDay) (key: 'drawer-day-close', label: l10n.tillDayTitle, open: () => context.push('/till/day')),
      if (showJournal) (key: 'drawer-journal', label: l10n.tillDrawerJournal, open: () => context.push(Routes.tillJournal)),
      if (showTse && workspaceId != null) (key: 'drawer-tse', label: l10n.tillDrawerTse, open: () => runTillAct(context, 'tse', () => _openTse(context, ref, workspaceId))),
      if (showFiscalExport && workspaceId != null)
        (key: 'drawer-dsfinvk', label: l10n.tillDrawerFiscalExport, open: () => runTillAct(context, 'dsfinvk', () async {
          final release = await ref.read(appVersionProvider.future);
          if (context.mounted) await showDsfinvkExportSheet(context, workspaceId: workspaceId, software: release);
        })),
    ];
    // The doors are worded where the desk's crumbs carry the page's name; a narrower bar keeps its title whole and holds
    // them in one menu.
    final worded = window.atLeast(WindowClass.large);
    final add = canManage && workspaceId != null ? () => showTillEditSheet(
            context,
            ref.read(tillDrawerCommandsProvider(workspaceId)),
            // #4631 -- a new till is set up whole: its site, its receipt, its drawer and its notes and coins
            currency: currency,
            drawers: drawerTransports,
            offerSellingPlace: ref.read(tillSellingPlaceOfferedProvider),
          ) : null;
    const addKey = ValueKey('drawer-add-till');
    // On a phone the worded main action has no room beside the title: it stands in the bar under the thumb.
    final addBelow = window == WindowClass.compact;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.tillDrawerManage, // #4633 the menu's name
        actions: [
          if (worded)
            for (final door in doors) TextButton(key: ValueKey(door.key), onPressed: door.open, child: Text(door.label)),
          if (add != null && !addBelow) pageBarAction(key: addKey, label: l10n.tillDrawerAddTill, onPressed: add),
          if (!worded && doors.isNotEmpty)
            PageMoreMenu(
              key: const ValueKey('drawer-doors'),
              entries: [
                for (final door in doors) PageMoreEntry(key: ValueKey(door.key), label: door.label, onSelected: door.open),
              ],
            ),
          HelpDot(l10n.tillDrawerManage, anchor: MoneyHelpAnchor.moneyTillDrawer)],
      ),
      bottomNavigationBar: add != null && addBelow
          ? BottomActionBar(actions: [FilledButton(key: addKey, onPressed: add, child: Text(l10n.tillDrawerAddTill))])
          : null,
      body: workspaceId == null ? const LoadingView() : _Tills(workspaceId: workspaceId, currency: currency, canManage: canManage, showBoards: showBoards, showConsole: showConsole, drawerTransports: drawerTransports),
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
    if (connected && context.mounted) ref.invalidate(tseStatusProvider(workspaceId));
  }
}

/// A door of the page's bar: the key its control carries, its words and where it leads.
typedef _Door = ({String key, String label, VoidCallback open});

/// What the tills page keeps side by side, by the room its body has.
abstract final class _TillsMetrics {
  // content-fit: two till cards, each holding its buttons whole, beside the console's column
  static const double twoColumns = 880;

  // content-fit: three till cards beside the console's column
  static const double threeColumns = 1320;

  // content-fit: a line of the console, a product's name and its price side by side
  static const double sideWidth = 320;
}

class _Tills extends ConsumerWidget {
  const _Tills({required this.workspaceId, required this.currency, required this.canManage, required this.showBoards, required this.showConsole, required this.drawerTransports});

  final String workspaceId;
  final String currency;
  final bool canManage;
  final bool showBoards;
  final bool showConsole;
  final List<TillDrawerTransport> drawerTransports;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody(
          value: ref.watch(tillDrawerProvider(workspaceId)),
          refusal: (e) => drawerRefusalWords(l10n, e),
          retryKey: const ValueKey('drawer-retry'),
          onRetry: () => ref.invalidate(tillDrawerProvider(workspaceId)),
          data: (tills) {
            final none = EmptyState(
              key: const ValueKey('drawer-no-tills'),
              icon: Icons.point_of_sale_outlined,
              title: canManage ? l10n.tillDrawerNoTills : l10n.tillDrawerNoTillsPerson,
            );
            return _TillsLayout(
              cards: [
                for (final t in tills) TillCard(workspaceId: workspaceId, currency: currency, till: t, canManage: canManage, drawerTransports: drawerTransports),
              ],
              none: none,
              // a terminal rings up a sale with or without a till set up here: the console is there in both layouts
              side: [
                if (showConsole) TerminalConsole(workspaceId: workspaceId),
                if (showBoards) TillBoardCashierCard(workspaceId: workspaceId),
              ],
            );
          },
        );
  }
}

/// The page's body by the room it has: the [cards] in a grid with [side] in a column beside them, or all of it in one
/// column. [none] stands where the cards would, when there is no till.
class _TillsLayout extends StatelessWidget {
  const _TillsLayout({required this.cards, required this.none, required this.side});

  final List<Widget> cards;
  final Widget none;
  final List<Widget> side;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= _TillsMetrics.threeColumns ? 3 : box.maxWidth >= _TillsMetrics.twoColumns ? 2 : 1;
      if (columns == 1) {
        // one column: the console first, as a phone had it
        return ListView(
          padding: AppSpacing.mdAll,
          children: [
            ...side,
            if (cards.isEmpty) none,
            for (final card in cards) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: card),
          ],
        );
      }
      return ListView(
        padding: AppSpacing.mdAll,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(child: cards.isEmpty ? none : _TillGrid(columns: columns, cards: cards)),
              SizedBox(width: _TillsMetrics.sideWidth, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: side)),
            ],
          ),
        ],
      );
    },
  );
}

/// The till cards in rows of [columns]; the cards of a row are as tall as the tallest of them.
class _TillGrid extends StatelessWidget {
  const _TillGrid({required this.columns, required this.cards});

  final int columns;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => Column(
    spacing: AppSpacing.md,
    children: [
      for (var first = 0; first < cards.length; first += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              for (var i = first; i < first + columns; i++) Expanded(child: i < cards.length ? cards[i] : const SizedBox.shrink()),
            ],
          ),
        ),
    ],
  );
}
