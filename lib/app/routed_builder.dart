// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4057 — a builder that follows the router. The router's information provider
// notifies on a navigation, but not on an imperative pop (the in-app Back from
// a pushed page): that reaches the delegate, and while the navigator is
// building. The window drawn around the pages must redraw its chrome for the
// page it came back to, so it also hears the delegate, after the frame, and
// only when the path it drew is no longer the router's.
//
// The path is handed to the builder, which must not ask the router itself: what
// it draws may be built again in the very frame of the pop (a page that comes
// back reads its business anew), and drawing the other chrome then mounts the
// navigator again from the address last reported -- the page just left, without
// the argument it was opened with.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';

import 'route_ownership.dart' show currentRouteOf;

/// Builds with [builder], again whenever [router]'s information changes, and
/// again after the frame in which the router's path stopped being the one
/// last built.
class RoutedBuilder extends StatefulWidget {
  const RoutedBuilder({
    required this.router,
    required this.builder,
    super.key,
  });

  final GoRouter router;

  /// Draws the window for [path], the page shown.
  final Widget Function(BuildContext context, String path) builder;

  @override
  State<RoutedBuilder> createState() => _RoutedBuilderState();
}

class _RoutedBuilderState extends State<RoutedBuilder> {
  /// The path the window is drawn for.
  String? _built;

  /// Whether the next build may take the router's path: said by a navigation, or
  /// after the frame of a pop. Any other build keeps the path drawn.
  bool _follow = true;

  // #4821 — the page shown now: a redirect is reported to the information
  // provider only after the frame, and without a notice.
  String get _path => currentRouteOf(widget.router).path;

  @override
  void initState() {
    super.initState();
    widget.router.routeInformationProvider.addListener(_informed);
    widget.router.routerDelegate.addListener(_delegated);
  }

  @override
  void didUpdateWidget(RoutedBuilder old) {
    super.didUpdateWidget(old);
    if (old.router == widget.router) return;
    _follow = true;
    old.router.routeInformationProvider.removeListener(_informed);
    old.router.routerDelegate.removeListener(_delegated);
    widget.router.routeInformationProvider.addListener(_informed);
    widget.router.routerDelegate.addListener(_delegated);
  }

  @override
  void dispose() {
    widget.router.routeInformationProvider.removeListener(_informed);
    widget.router.routerDelegate.removeListener(_delegated);
    super.dispose();
  }

  void _informed() {
    if (mounted) setState(() => _follow = true);
  }

  void _delegated() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _path != _built) setState(() => _follow = true);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final path = _follow ? _path : _built ?? _path;
    _follow = false;
    return widget.builder(context, _built = path);
  }
}
