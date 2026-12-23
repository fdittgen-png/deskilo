// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// A full page another screen opens (#2388): a path the router, the route
/// policy and the route registry see, instead of a `Navigator.push` of a
/// `MaterialPageRoute` that has no path at all.
///
/// The page is built from an argument the opener holds ([T]): a pushed
/// page used to receive it as a constructor argument, and a route carries
/// it as `extra`. A link that arrives without it (a reload on the web, a
/// typed address) goes to [fallback] — the screen the page is opened
/// from — rather than building a page with nothing to show.
class PageSpec<T> {
  const PageSpec(
    this.path,
    this.build, {
    required this.fallback,
    this.fullscreenDialog = false,
  });

  /// The page's location, unique among the router's paths.
  final String path;

  /// The page for [T].
  final Widget Function(T argument) build;

  /// Where a link without the argument lands.
  final String fallback;

  /// A full-screen task with a close button instead of a back arrow.
  final bool fullscreenDialog;

  /// The route the router registers for this page. [guard], when given,
  /// is asked after the argument check: a page a feature owns redirects
  /// while the feature is off, like every other route it owns. [under], when
  /// given, is the parent route's path the page is nested in (a page drawn
  /// inside a shell's branch, #4795 slice 9c): the route takes the rest of
  /// [path], and the page keeps its whole address. [onExit], when given, is
  /// asked before the page is left by the router (a menu entry, a link, the
  /// browser): an editor passes `LeaveGuards.mayLeave` (#5242).
  GoRoute route({GoRouterRedirect? guard, String? under, ExitCallback? onExit}) => GoRoute(
    path: under == null ? path : _below(under),
    onExit: onExit,
    redirect: (context, state) => state.extra is T
        ? guard?.call(context, state)
        : fallback,
    pageBuilder: (_, state) => MaterialPage<Object?>(
      key: state.pageKey,
      fullscreenDialog: fullscreenDialog,
      child: build(state.extra as T),
    ),
  );

  String _below(String parent) {
    assert(path.startsWith('$parent/'), '$path is not below $parent');
    return path.substring(parent.length + 1);
  }

  /// The app's router, when it carries this page; null in a host
  /// without one or with a router of its own (a test harness).
  GoRouter? _routerFor(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return null;
    final match = router.configuration.findMatch(Uri.parse(path));
    return match.isEmpty ? null : router;
  }

  /// Opens the page for [argument]. Inside the app that is a route push;
  /// a widget pumped without the app's router (a test harness) gets the
  /// same page pushed directly.
  Future<R?> open<R>(BuildContext context, T argument) {
    final router = _routerFor(context);
    if (router != null) return router.push<R>(path, extra: argument);
    return Navigator.of(context).push<R>(
      MaterialPageRoute<R>(
        fullscreenDialog: fullscreenDialog,
        builder: (_) => build(argument),
      ),
    );
  }

  /// Opens the page for [argument] in place of the current one.
  Future<R?> replace<R>(BuildContext context, T argument) {
    final router = _routerFor(context);
    if (router != null) return router.pushReplacement<R>(path, extra: argument);
    return Navigator.of(context).pushReplacement<R, Object?>(
      MaterialPageRoute<R>(
        fullscreenDialog: fullscreenDialog,
        builder: (_) => build(argument),
      ),
    );
  }
}

/// Opens [location] — a route the router already has — or, without a
/// router (a test harness), the page [orBuild] builds.
Future<R?> openLocation<R>(
  BuildContext context,
  String location, {
  required WidgetBuilder orBuild,
}) {
  final router = GoRouter.maybeOf(context);
  if (router != null) return router.push<R>(location);
  return Navigator.of(context).push<R>(MaterialPageRoute<R>(builder: orBuild));
}

/// Opens the page [build] builds over the full-screen task [task] stands in,
/// on the task's own navigator. For a page a person also reaches at its
/// address: the router's pages lie under an open task, so a push of the
/// address from inside it would not be seen. Back returns to the task.
Future<R?> openOverTask<R>(BuildContext task, WidgetBuilder build) =>
    Navigator.of(task).push<R>(MaterialPageRoute<R>(builder: build));
