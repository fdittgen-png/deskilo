// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 2 -- what a record's page offers now (send a quote, confirm an order, open its invoice), declared once
// and placed by the window: on a phone the buttons stand in the BottomActionBar under the record; from the expanded
// class the main action (the last) is the bar's worded pageBarAction and the others come first in its More menu. The
// phone's bar is never drawn across a desk.
import 'package:flutter/material.dart';

import '../adaptive/window_class.dart';
import 'bottom_action_bar.dart';
import 'kit_metrics.dart';
import 'page_bar.dart';
import 'page_more_menu.dart';

/// One action of a record's page. [onPressed] null: offered, but not now (an action in flight).
@immutable
class RecordPageAction {
  const RecordPageAction({required this.key, required this.label, required this.onPressed});

  /// The button's (or the More line's) own key, so a test and the recorder press what a person presses.
  final ValueKey<String> key;
  final String label;
  final VoidCallback? onPressed;
}

/// Whether a record's actions stand in its bar: from the expanded window class. Below it, in the bottom bar.
bool _recordActionsInBar(BuildContext context) => WindowClass.of(context).atLeast(WindowClass.expanded);

/// The bar's main action at the desk: the last of [actions] as `pageBarAction`. Nothing on a phone.
List<Widget> recordBarActions(BuildContext context, List<RecordPageAction> actions) => [
  if (_recordActionsInBar(context) && actions.isNotEmpty)
    pageBarAction(key: actions.last.key, label: actions.last.label, onPressed: actions.last.onPressed),
];

/// The other actions at the desk, as the first lines of the More menu. None on a phone, where they are buttons.
List<PageMoreEntry> recordMoreEntries(BuildContext context, List<RecordPageAction> actions) => [
  if (_recordActionsInBar(context))
    for (final a in actions.take(actions.length - 1))
      if (a.onPressed case final run?) PageMoreEntry(key: a.key, label: a.label, onSelected: run),
];

/// The bottom bar of a phone: every action, the main one last and filled. Null at the desk or with nothing to do.
Widget? recordBottomBar(BuildContext context, List<RecordPageAction> actions) {
  if (_recordActionsInBar(context) || actions.isEmpty) return null;
  return BottomActionBar(
    actions: [
      for (final (i, a) in actions.indexed)
        if (i == actions.length - 1)
          FilledButton(key: a.key, onPressed: a.onPressed, child: Text(a.label, textAlign: TextAlign.center))
        else
          OutlinedButton(key: a.key, onPressed: a.onPressed, child: Text(a.label, textAlign: TextAlign.center)),
    ],
  );
}

/// The actions of a record standing beside its table, as a strip under its pane header: the pane is narrow, and its
/// one line keeps the record's whole name (recordPaneBar's `bottom`).
PreferredSizeWidget recordPaneActionRow(List<Widget> actions) => PreferredSize(
  preferredSize: const Size.fromHeight(KitMetrics.minTarget + KitMetrics.gap),
  child: Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Row(mainAxisSize: MainAxisSize.min, children: actions),
  ),
);
