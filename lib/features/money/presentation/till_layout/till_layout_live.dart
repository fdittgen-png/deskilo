// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till's own panels as a layout places them: the total and the change, the basket at a glance, and the
// notes a customer may hand over. Each reads the sale as it stands and calls the till's existing commands: a note pays
// the sale in cash like the cash window's own chip, and the basket's lines stay the basket's to change.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show Currencies, cashNotesOf;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../domain/till_quantity.dart';
import '../../domain/till_reach.dart';
import '../till_note_dialog.dart';
import '../till_session.dart';

/// A tool's cell: its content centred, scrolled when the cell is smaller than it.
Widget _panel(Widget child, {Key? key}) => Card(
  key: key,
  child: Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: child,
    ),
  ),
);

/// The total to pay of the sale on the screen, and once a cash sale is made, the change to hand back.
class TillTotalTool extends StatelessWidget {
  const TillTotalTool({super.key, required this.state});

  final ValueListenable<TillState> state;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TillState>(
    valueListenable: state,
    builder: (context, s, _) {
      final l10n = context.l10n;
      final totals = s.sold?.totals ?? s.draft?.totals;
      final change = s.sold == null ? null : s.change;
      final money = totals == null
          ? null
          : appFormatOf(context).moneyIn(totals.currency);
      return _panel(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              key: const ValueKey('till-layout-total'),
              money == null
                  ? l10n.tillLayoutKindTotal
                  : l10n.tillTotalDue(money.formatMinor(totals!.grossMinor)),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            // #4820 -- change only when some is due: a card sale or an exact amount gives none back
            if (money != null && change != null && change > 0)
              Text(
                key: const ValueKey('till-layout-change'),
                l10n.tillChangeDue(money.formatMinor(change)),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      );
    },
  );
}

/// #4583 -- the customer's note of the sale and the action that changes it, as the basket offers them.
class TillNoteTool extends StatelessWidget {
  const TillNoteTool({super.key, required this.session});

  final TillSession session;

  @override
  Widget build(BuildContext context) =>
      _panel(TillNoteControl(session: session, centered: true));
}

/// The basket at a glance: how many lines and what they come to. The lines themselves are changed in the basket.
class TillBasketTool extends StatelessWidget {
  const TillBasketTool({super.key, required this.state});

  final ValueListenable<TillState> state;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TillState>(
    valueListenable: state,
    builder: (context, s, _) {
      final l10n = context.l10n;
      final totals = s.draft?.totals;
      return _panel(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              key: const ValueKey('till-layout-basket-lines'),
              l10n.tillLayoutBasketLines(s.lines.length),
              textAlign: TextAlign.center,
            ),
            if (totals != null && s.sold == null)
              Text(
                appFormatOf(context)
                    .moneyIn(totals.currency)
                    .formatMinor(totals.grossMinor),
                style: Theme.of(context).textTheme.titleMedium,
              ),
          ],
        ),
      );
    },
  );
}

/// The notes a customer may hand over for the sale's total: a tap pays the sale in cash with that note, and the till
/// says the change. Nothing to pay yet, or the sale made: the notes wait.
class TillCashNotesTool extends StatelessWidget {
  const TillCashNotesTool({
    super.key,
    required this.state,
    required this.onGiven,
  });

  final ValueListenable<TillState> state;

  /// Pays the sale in cash with the amount handed over, in minor units.
  final void Function(int givenMinor) onGiven;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TillState>(
    valueListenable: state,
    builder: (context, s, _) {
      final draft = s.draft;
      if (draft == null || s.sold != null || s.busy) {
        return _panel(
          Text(
            context.l10n.tillLayoutKindCashNotes,
            textAlign: TextAlign.center,
          ),
        );
      }
      final total = draft.totals.grossMinor;
      final currency = draft.totals.currency;
      final money = appFormatOf(context).moneyIn(currency);
      final notes = tillCashSuggestions(
        total,
        minorDigits: Currencies.minorDigits(currency),
        notes: cashNotesOf(currency),
      );
      return _panel(
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final amount in notes)
              ActionChip(
                key: ValueKey('till-layout-note-$amount'),
                label: Text(money.formatMinor(amount)),
                onPressed: () => onGiven(amount),
              ),
          ],
        ),
      );
    },
  );
}

/// Above a page of the layout that has no item to ring up: says so in words, and offers all the items. On a narrow window its
/// button takes the whole width; on a wider one it stands in the middle.
class TillEmptyPageNotice extends StatelessWidget {
  const TillEmptyPageNotice({super.key, required this.kind, required this.page, required this.onAllItems});

  final TillEmptyPage kind;

  /// The page's name.
  final String page;

  /// Shows every item the business sells.
  final VoidCallback onAllItems;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final narrow = !WindowClass.of(context).atLeast(WindowClass.medium);
    final button = FilledButton(key: const ValueKey('till-page-all-items'), onPressed: onAllItems, child: Text(l10n.tillAllItems));
    return Padding(
      key: const ValueKey('till-page-empty'),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          Text(kind == TillEmptyPage.otherSize ? l10n.tillPageOtherSize(page) : l10n.tillPageNoItem(page), textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.md),
          button,
        ],
      ),
    );
  }
}
