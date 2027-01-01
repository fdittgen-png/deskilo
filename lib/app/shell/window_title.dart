// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3605 (the title half of #3613) — the window's, or the browser tab's,
// title names where the person is: "place — business — DesKilo"; with no
// business selected "place — DesKilo"; a page the person's menu has no entry
// for, its own name; a public page the app's name alone; an account page its own
// name (#4795 row 13), "Assistants — DesKilo". The same
// rule on the desk and off it, so a tab on a phone reads as a window does.
// The place is the one the desk's breadcrumb names (desk_frame.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/kit/page_title.dart';
import '../../core/window/native_window_title.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../route_classes.dart';
import 'desk_frame.dart';
import 'shell_menu.dart';

/// [child], the whole app at [path], under the window title it names.
class WindowTitle extends StatelessWidget {
  const WindowTitle({
    required this.router,
    required this.path,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) => InheritedGoRouter(
    goRouter: router,
    child: _Title(path: path, child: child),
  );
}

class _Title extends ConsumerWidget {
  const _Title({required this.path, required this.child});

  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chrome = chromeOf(path);
    // A name still read is empty: the window keeps the place's until it is known.
    final told = PageNameScope.nameOf(context);
    final pageName = told == null || told.isEmpty ? null : told;
    // A page of the business is named by its place in the navigation; an account page (#4795 row 13) by its own
    // name, as its bar shows it. A public page keeps the app's name alone.
    final place = switch (chrome) {
      // #3789 — the window's title is the breadcrumb's last crumb; the page's own name where this person's menu, or a
      // phone's, has no entry for it.
      RouteChrome.desk => withPageName(
        deskPlaceOf(context, ref, GoRouter.of(context), path).crumbs,
        pageName,
      ).lastOrNull?.label ?? pageName,
      RouteChrome.account => pageName,
      _ => null,
    };
    // the account is the person's, not the business's: its pages name no business
    final business = chrome == RouteChrome.desk ? ref.watch(currentWorkspaceProvider).value?.name : null;
    final app = l10n.appTitle;
    final title = place == null
        ? app
        : business == null
        ? l10n.windowTitleNoBusiness(place, app)
        : l10n.windowTitle(place, business, app);
    // #3621 — the program window follows the page through the runner's channel.
    unawaited(ref.read(nativeWindowTitleProvider).set(title));
    return Title(
      key: const ValueKey('window-title'),
      title: title,
      color: Theme.of(context).colorScheme.primary,
      child: child,
    );
  }
}
