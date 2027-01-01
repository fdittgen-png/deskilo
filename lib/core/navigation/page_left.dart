// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tells a widget that the person went to another entry of the menu. A main
// destination keeps its pages alive while another one is on screen, so a page
// left that way is neither disposed nor rebuilt; and a record opened over the
// page looks the same from inside. The router's history tells them apart: a
// page under a record still stands in it, a page left does not.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';

/// Calls [onLeft] when the page around [child] leaves the router's history
/// while it is kept alive. Outside a router, or in a dialog, never.
class PageLeft extends StatefulWidget {
  const PageLeft({required this.onLeft, required this.child, super.key});

  final VoidCallback onLeft;
  final Widget child;

  @override
  State<PageLeft> createState() => _PageLeftState();
}

class _PageLeftState extends State<PageLeft> {
  GoRouterDelegate? _delegate;
  LocalKey? _page;
  bool _here = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = ModalRoute.settingsOf(context);
    _page = settings is Page<Object?> ? settings.key : null;
    final delegate = GoRouter.maybeOf(context)?.routerDelegate;
    if (delegate == _delegate) return;
    _delegate?.removeListener(_follow);
    _delegate = delegate?..addListener(_follow);
    _here = _inHistory();
  }

  @override
  void dispose() {
    _delegate?.removeListener(_follow);
    super.dispose();
  }

  /// Compares the page's place in the history with the one before.
  void _follow() {
    final before = _here;
    _here = _inHistory();
    if (mounted && before && !_here) widget.onLeft();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// Whether the page around this widget stands in the router's history.
  bool _inHistory() {
    final page = _page;
    final delegate = _delegate;
    if (page == null || delegate == null) return false;
    return _holds(delegate.currentConfiguration.matches, page);
  }
}

/// Calls [onLeft] once, when [router] shows a page at another address than the one it shows after this frame; another
/// query is the same page. Answers how to stop waiting for that.
VoidCallback whenAddressLeft(GoRouter router, VoidCallback onLeft) {
  final delegate = router.routerDelegate;
  String? shown() => delegate.currentConfiguration.isEmpty ? null : router.state.uri.path;
  String? page;
  var waiting = true;
  late final VoidCallback look;
  void stop() {
    waiting = false;
    delegate.removeListener(look);
  }

  // The router tells of a page while it is being built, and may redirect at once: the address is read after the frame.
  look = () => SchedulerBinding.instance
    ..addPostFrameCallback((_) {
      if (!waiting) return;
      final now = shown();
      if (page == null || now == null) {
        page = now;
      } else if (now != page) {
        stop();
        onLeft();
      }
    })
    ..ensureVisualUpdate();
  delegate.addListener(look);
  look();
  return stop;
}

/// Whether [page] is one of [matches], in the branches they hold, or in what
/// was pushed over them.
bool _holds(List<RouteMatchBase> matches, LocalKey page) => matches.any(
  (m) =>
      m.pageKey == page ||
      switch (m) {
        ShellRouteMatch(:final matches) => _holds(matches, page),
        ImperativeRouteMatch(:final matches) => _holds(matches.matches, page),
        _ => false,
      },
);
