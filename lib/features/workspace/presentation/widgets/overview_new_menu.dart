// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's one main action, "New": a menu anchored to it with
// what this person may create (overviewNewActionsProvider). At the desk it is
// the bar's worded pageBarAction; on a phone it stands in the BottomActionBar.
// With nothing to create there is no button.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../providers/overview_new_actions.dart';

/// Whether "New" stands in the bar: from the expanded window class, as a record's actions do.
bool _inBar(BuildContext context) => WindowClass.of(context).atLeast(WindowClass.expanded);

/// The Overview's bar. [inShell]: inside the navigation shell, whose own bar names the page; there the Overview has
/// a bar only at the desk with something to create. Elsewhere the page names itself, [title].
PreferredSizeWidget? overviewBar(
  BuildContext context, {
  required bool inShell,
  required String title,
  required List<NewAction> actions,
}) {
  final withNew = actions.isNotEmpty && _inBar(context);
  if (!withNew) return inShell ? null : AppBar(title: PageTitle(title));
  return pageBar(
    context,
    title: inShell ? context.l10n.overviewTitle : title,
    actions: [_NewMenu(actions: actions, inBar: true)],
  );
}

/// The phone's bottom bar with "New". Null at the desk or with nothing to create.
Widget? overviewNewBottomBar(BuildContext context, List<NewAction> actions) {
  if (actions.isEmpty || _inBar(context)) return null;
  return BottomActionBar(actions: [_NewMenu(actions: actions, inBar: false)]);
}

/// "New" and its menu, anchored to the button.
class _NewMenu extends StatelessWidget {
  const _NewMenu({required this.actions, required this.inBar});

  final List<NewAction> actions;
  final bool inBar;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final a in actions)
        MenuItemButton(
          key: ValueKey('overview-new-${a.id}'),
          onPressed: () => a.run(context),
          child: Text(a.label),
        ),
    ],
    builder: (context, controller, _) {
      void toggle() => controller.isOpen ? controller.close() : controller.open();
      const key = ValueKey('overview-new');
      final label = context.l10n.overviewNew;
      return inBar
          ? pageBarAction(key: key, label: label, onPressed: toggle)
          : FilledButton(key: key, onPressed: toggle, child: Text(label, textAlign: TextAlign.center));
    },
  );
}
