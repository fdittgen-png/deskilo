// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'adaptive/window_class.dart';
import 'me_kit/me_peek.dart';
import 'me_kit/me_side_panel.dart';
import 'me_kit/me_tokens.dart';
import 'open_modal.dart';

/// The one way the app opens a bottom sheet (#2388).
///
/// Every sheet goes through here, so a decision about sheets — a drag
/// handle, a maximum width on a desktop window, the safe area, the
/// keyboard — is taken once instead of in each of the hundred callers. The
/// parameters and their defaults are `showModalBottomSheet`'s, so moving a
/// caller here changes nothing it shows; the body of a form sheet is a
/// `SheetShell` (form_sheet.dart), which scrolls and clears the keyboard
/// and the system bar. It opens once (#4722, open_modal.dart).
///
/// In Me a sheet opens where a date of the calendar does: in the panel at the
/// side at the desk, and with its handle from below on a phone, over the whole
/// page with the bar at its end.
///
/// It lies over the whole page area with one shade, and a touch anywhere beside it closes it.
///
/// Both ways are opened here and not in a helper: the list of surfaces leaves
/// out what the kit's own openers call, and names whoever called them.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool? showDragHandle,
  bool useSafeArea = false,
  BoxConstraints? constraints,
  AnimationStyle? sheetAnimationStyle,
}) {
  final inMe = Theme.of(context).extension<MeTokens>() != null;
  if (inMe && WindowClass.of(context).atLeast(WindowClass.expanded)) {
    return showMeSidePanel<T>(context, builder: builder);
  }
  return openModal<T>(context, kind: ModalKind.sheet, () => showModalBottomSheet<T>(
    context: context,
    builder: builder,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle ?? (inMe ? true : null),
    useSafeArea: useSafeArea,
    // over the whole window, not over the page alone: the room a page leaves free at its sides would stay bright
    useRootNavigator: true,
    // one that only says how high it may be would else be as wide as a tablet
    constraints: inMe ? constraints?.enforce(const BoxConstraints(maxWidth: MeLayout.sheetWidth)) : constraints,
    sheetAnimationStyle: sheetAnimationStyle,
  ));
}

/// The body of a sheet that is a choice between two or three things. In Me, where it opens in the panel, it says by its
/// [title] what it is about; on a business's page the row that asked for it has just been touched.
class SheetChoices extends StatelessWidget {
  const SheetChoices({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final choices = Column(mainAxisSize: MainAxisSize.min, children: children);
    return Theme.of(context).extension<MeTokens>() == null
        ? SafeArea(child: choices)
        : MeSheet(title: title, child: SingleChildScrollView(child: choices));
  }
}
