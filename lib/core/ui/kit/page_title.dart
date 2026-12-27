// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3789 — the desk names a place once. Its top bar already says where the
// page is (the breadcrumb: the group and the entry the navigation selects);
// a page's own bar under it does not say the entry's name a second time.
// [PageTitle] is the title of a page's own bar: on the desk, when its text is
// the selected entry's label, it draws nothing and says nothing to a screen
// reader; anywhere else (a phone, a medium window, a page whose name is not
// its place's, such as an open invoice) it is the plain text, as before.
import 'package:flutter/widgets.dart';

import 'bar_title.dart';
import 'skeleton.dart';

/// The label of the entry the desk's navigation selects, provided by the
/// desk around its pages; absent off the desk.
class DeskPlaceLabel extends InheritedWidget {
  const DeskPlaceLabel({required this.label, required super.child, super.key});

  /// The selected entry's label; null when nothing is selected.
  final String? label;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DeskPlaceLabel>()?.label;

  @override
  bool updateShouldNotify(DeskPlaceLabel old) => old.label != label;
}

/// The name the top page's own bar gives it, for the desk's crumbs and the
/// window title (#3789): "Settings › Colours". The app holds one for its
/// address and forgets it when the address changes; the top route's
/// [PageTitle] tells it the name after its frame.
class PageNameScope extends StatefulWidget {
  const PageNameScope({required this.path, required this.child, super.key});

  /// The app's address: a new one forgets the name of the page before.
  final String path;
  final Widget child;

  /// The name of the top page, for a widget that shows it (and rebuilds when
  /// it changes).
  static String? nameOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_PageNameInherited>()
      ?.notifier
      ?.name;

  static _PageName? _of(BuildContext context) => context
      .getInheritedWidgetOfExactType<_PageNameInherited>()
      ?.notifier;

  @override
  State<PageNameScope> createState() => _PageNameScopeState();
}

class _PageNameScopeState extends State<PageNameScope> {
  final _name = _PageName();

  @override
  void didUpdateWidget(PageNameScope old) {
    super.didUpdateWidget(old);
    // Forgotten without a notice: everything under is built again for the
    // new address, and its page tells its own name after the frame.
    if (old.path != widget.path) _name.forget();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PageNameInherited(
    notifier: _name,
    child: _ScopePath(path: widget.path, child: widget.child),
  );
}

/// The address the name belongs to: a [PageTitle] depends on it, so a new
/// address (even one set after the page was built) has the top page tell
/// its name again.
class _ScopePath extends InheritedWidget {
  const _ScopePath({required this.path, required super.child});

  final String path;

  @override
  bool updateShouldNotify(_ScopePath old) => old.path != path;
}

class _PageName extends ChangeNotifier {
  String? name;

  void forget() => name = null;

  void tell(String next) {
    if (name == next) return;
    name = next;
    notifyListeners();
  }
}

class _PageNameInherited extends InheritedNotifier<_PageName> {
  const _PageNameInherited({required super.notifier, required super.child});
}

/// Tells the window and the crumbs the [name] of a page that draws its name itself, as Me's pages do; [child] is that page.
/// It speaks where a [PageTitle] would: for the page on top of the app.
class NamesPage extends StatelessWidget {
  const NamesPage(this.name, {super.key, this.inPanel = false, required this.child});

  final String name;

  /// Whether the page stands in a panel of another one. The other one names the window then, unless the address shown is
  /// this page's own ([BesidePageTitle]).
  final bool inPanel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    _tell(context, name, inPanel: inPanel);
    return child;
  }

  /// Tells the scope [name] after the frame, while the page of [context] is the one the app shows.
  static void _tell(BuildContext context, String name, {bool inPanel = false}) {
    // The top route's title names the page; the route below takes over
    // when this one is popped (its isCurrent changes, this builds again).
    context.dependOnInheritedWidgetOfExactType<_ScopePath>();
    if (!_namesThePage(context, inPanel: inPanel)) return;
    final scope = PageNameScope._of(context);
    if (scope == null) return;
    // #4821 — asked again after the frame: a page pushed in this frame
    // is on top by then, and the page under it no longer names the app.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && _namesThePage(context, inPanel: inPanel)) scope.tell(name);
    });
  }

  /// Whether this title names the page the app shows: its page is on top
  /// ([_pageOnTop]), or drawn beside the page under it for the address shown.
  static bool _namesThePage(BuildContext context, {required bool inPanel}) =>
      (!inPanel && _pageOnTop(context)) || BesidePageTitle.shownFor(context);
}

/// A page bar's title: silent on the desk when it repeats the place's name.
/// The top route's title is also the page's name for the crumbs.
class PageTitle extends StatelessWidget {
  const PageTitle(
    this.text, {
    this.overflow,
    this.whenCut,
    this.loading = false,
    super.key,
  });

  final String text;
  final TextOverflow? overflow;

  /// #4094 -- what the bar shows instead of [text] when [text] does not fit
  /// its width at the theme's size: the part that tells this page from
  /// another (an invoice's number). The full [text] stays the name a screen
  /// reader gets and the name the crumbs hold.
  final String? whenCut;

  /// Whether the page's name is still read: a grey line stands for it here,
  /// and the empty [text] told to the crumbs has them draw one too.
  final bool loading;

  /// Whether [text] is the name the desk already shows for the place.
  static bool repeatsPlace(BuildContext context, String text) {
    final place = DeskPlaceLabel.of(context);
    return place != null && place == text;
  }

  @override
  Widget build(BuildContext context) {
    NamesPage._tell(context, text);
    if (repeatsPlace(context, text)) return const SizedBox.shrink();
    if (loading) return const SkeletonLine();
    final short = whenCut;
    // #4618 -- a title that does not fit beside the bar's way back and actions is drawn smaller, never cut
    if (short == null) {
      if (overflow != null) return Text(text, overflow: overflow);
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, maxLines: 1, softWrap: false),
      );
    }
    return CutTitle(text, whenCut: short, overflow: overflow);
  }
}

/// #3629 — a page drawn by the page under it for an address whose own entry
/// in the history draws nothing (`besidePage`): its route is not the top
/// one, so the page that draws it says when the address is the one shown,
/// and its title then names the page as a top route's does.
class BesidePageTitle extends InheritedWidget {
  const BesidePageTitle({
    required this.shown,
    required super.child,
    super.key,
  });

  /// Whether the address of the page under this is the one shown.
  final bool shown;

  static bool shownFor(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BesidePageTitle>()?.shown ??
      false;

  @override
  bool updateShouldNotify(BesidePageTitle old) => old.shown != shown;
}

/// #4821 — whether the page of [context] is the one on top of the whole app:
/// its route is current in its own navigator and in every navigator around it,
/// and its tab is the one shown. A tab's page stays current in the tab's own
/// navigator under a page pushed over the tabs, and in a tab not shown: it
/// names nothing there, so the crumbs never keep the page before.
bool _pageOnTop(BuildContext context) {
  if (!TickerMode.valuesOf(context).enabled) return false;
  var at = context;
  while (true) {
    final route = ModalRoute.of(at);
    if (route == null) return true;
    if (!route.isCurrent) return false;
    final navigator = route.navigator;
    if (navigator == null || !navigator.mounted) return true;
    at = navigator.context;
  }
}

/// The page name a bar's [title] holds: PageTitle's text, drawn or silent,
/// or a plain Text's (the task recorder names a screen by it).
String? pageNameOf(Widget? title) => switch (title) {
  PageTitle(:final text) => text,
  Text(:final data) => data,
  _ => null,
};
