// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3927 — a page's own bar, drawn only when it has something to show. On the
// desk the top bar's crumbs already say the page's name: a bar holding only
// that name would be an empty strip under them. [pageBar] then gives the
// page a bar of no height that still tells the desk the name ([PageTitle]),
// so the crumbs and the window's title keep it. A bar with a control (a
// leading, an action, the back of a pushed page, a tab bar) or a title that
// is not the place's name is drawn as before; off the desk, always.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../me_kit/me_page.dart';
import '../me_kit/me_tokens.dart';
import 'bar_title.dart';
import 'page_back_button.dart';
import 'page_title.dart';

/// The bar of a page titled [title], for [Scaffold.appBar]. [impliesBack] false: a page standing beside its list,
/// with no way back of its own.
PreferredSizeWidget pageBar(
  BuildContext context, {
  required String title,
  Widget? leading,
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
  bool impliesBack = true,
}) => titledPageBar(
  context,
  title: BarTitle(title),
  leading: leading,
  actions: actions,
  bottom: bottom,
  impliesBack: impliesBack,
);

/// [pageBar] for a [title] that says more than its words: what it shows when they do not fit (a record's number).
PreferredSizeWidget titledPageBar(
  BuildContext context, {
  required BarTitle title,
  Widget? leading,
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
  bool impliesBack = true,
}) {
  final impliedBack =
      impliesBack &&
      leading == null &&
      (ModalRoute.of(context)?.impliesAppBarDismissal ?? false);
  // the first page of all of Me opened over a business has nothing below it in Me: the way back is the shell's
  final shells = impliesBack && leading == null && !impliedBack ? MePageScope.maybeOf(context)?.start : null;
  final nothingToShow =
      PageTitle.repeatsPlace(context, title.text) &&
      leading == null &&
      shells == null &&
      actions.isEmpty &&
      bottom == null &&
      !impliedBack;
  if (nothingToShow) return QuietPageBar(title: title.text);
  // #4618 -- a page reached by a link has a way back where nothing implies one
  final back = leading ?? shells ?? (impliesBack ? PageBackButton.fallback(context) : null);
  return AppBar(
    title: PageTitle(title.text, whenCut: title.whenCut, loading: title.loading),
    // in Me a name follows the way back as closely as on the pages that draw their own head
    titleSpacing: Theme.of(context).extension<MeTokens>() != null && (back != null || impliedBack) ? 0 : null,
    leading: back,
    // #4795 -- a page standing beside its list has its own close, never a back arrow
    automaticallyImplyLeading: impliesBack,
    actions: actions,
    bottom: bottom,
  );
}

/// The bar of a page with no name of its own to show: one still waiting for its record, one that failed to read it,
/// one that only passes on to another page. Its way back and [actions] only; on the desk, where nothing implies a
/// way back and there is no action, no bar at all, never an empty strip.
PreferredSizeWidget untitledPageBar(
  BuildContext context, {
  Widget? leading,
  List<Widget> actions = const [],
}) {
  final back = leading ?? PageBackButton.fallback(context);
  final impliedBack =
      ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
  if (back == null && actions.isEmpty && !impliedBack) {
    return const PreferredSize(
      preferredSize: Size.zero,
      child: SizedBox.shrink(),
    );
  }
  return AppBar(leading: back, actions: actions);
}

/// #4795 slice 1 -- the recipe of a list with an editor task, every records page the same: `pageBar` with one
/// `pageBarAction` worded "New …" (the page's main action), a `RecordsTable` for the rows, and the editor opened
/// on the kit's task surface (a sheet on a phone, a dialog or the side panel on the desk). No floating button, no
/// icon-only "+".
///
/// #4492 — the one main action of a page's bar (sheets A1 and B1 of
/// docs/design/ux-2026-11): filled and worded, never an icon alone, the same
/// on every records page. [key] is the button's own, so a test and the
/// recorder press what a person presses. Null [onPressed] disables it.
Widget pageBarAction({
  required Key key,
  required String label,
  required VoidCallback? onPressed,
}) => Builder(
  // #4492 — never wider than half the window: on a narrow phone at large
  // text the words end in an ellipsis rather than push the bar over.
  builder: (context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width / 2,
      ),
      child: FilledButton(
        key: key,
        onPressed: onPressed,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  ),
);

/// A page's bar on the desk when it would show nothing but the place's
/// name: no height, the name told to the desk. Public for the tests that
/// read a page's name from its bar.
@visibleForTesting
class QuietPageBar extends StatelessWidget implements PreferredSizeWidget {
  const QuietPageBar({required this.title, super.key});

  /// The page's name, told to the desk's crumbs and the window's title.
  final String title;

  @override
  Size get preferredSize => Size.zero;

  @override
  Widget build(BuildContext context) => PageTitle(title);
}
