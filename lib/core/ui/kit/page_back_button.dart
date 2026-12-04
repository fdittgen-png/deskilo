// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4618 -- every page shows, at its top left, the menu or a way back. On the desk the sidebar is the menu; in the shell's
// tabs the bottom bar is; a pushed page has the back its route implies. A page reached by a link, with nothing below it to
// go back to, had neither: [PageBackButton] is its back -- it pops when there is a page below, and otherwise goes to the
// nearest address above this one that the router knows (the home at worst).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'page_title.dart';

/// The back of a page that may have nothing below it.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key});

  /// The leading a page's own bar needs, or null where it has one already: on the desk (the sidebar is the menu), in the
  /// shell's tabs (the bottom bar is), and where the route implies its back.
  static Widget? fallback(BuildContext context) {
    if (context.getInheritedWidgetOfExactType<DeskPlaceLabel>() != null) return null;
    if (context.findAncestorWidgetOfExactType<StatefulNavigationShell>() != null) return null;
    final route = ModalRoute.of(context);
    // only the page on top needs one; a page under another (a step over its guide) has its own
    if (route != null && (!route.isCurrent || route.impliesAppBarDismissal)) return null;
    if (GoRouter.maybeOf(context) == null) return null;
    return const PageBackButton(key: ValueKey('page-back'));
  }

  /// The nearest address above [uri] that [router] knows; the home when none is.
  static String parentOf(GoRouter router, Uri uri) {
    final segments = [...uri.pathSegments];
    while (segments.isNotEmpty) {
      segments.removeLast();
      if (segments.isEmpty) break;
      final candidate = '/${segments.join('/')}';
      if (router.configuration.findMatch(Uri.parse(candidate)).isNotEmpty) return candidate;
    }
    return '/';
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const BackButtonIcon(),
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onPressed: () {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
        return;
      }
      final router = GoRouter.of(context);
      router.go(parentOf(router, router.routeInformationProvider.value.uri));
    },
  );
}
