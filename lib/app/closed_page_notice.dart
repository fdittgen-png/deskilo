// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4866 — a page closed to the person (a function switched off, a right not
// held) lands on their own start page, and they are told why there. The
// router's redirects hold the reason ([ClosedPageNotices.hold]); the host
// below says it once the page they landed on is drawn. Nothing else reads
// it: the landing page's title and highlighted entry follow the route on
// screen (route_ownership.dart).
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/ui/app_snack.dart';
import 'route_access.dart' show RouteRefusal;

/// The reason a redirect refused the last page asked for, until it is said.
class ClosedPageNotices extends ChangeNotifier {
  RouteRefusal? _held;

  /// A redirect refused a page for [reason].
  void hold(RouteRefusal reason) {
    _held = reason;
    notifyListeners();
  }

  /// The reason held, once.
  RouteRefusal? take() {
    final held = _held;
    _held = null;
    return held;
  }
}

/// The app's one holder of the closed-page reason.
final closedPageNoticesProvider = Provider<ClosedPageNotices>((ref) {
  final notices = ClosedPageNotices();
  ref.onDispose(notices.dispose);
  return notices;
});

/// Says why a page was closed, on the page the person landed on.
class ClosedPageNoticeHost extends ConsumerStatefulWidget {
  const ClosedPageNoticeHost({
    required this.router,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<ClosedPageNoticeHost> createState() =>
      _ClosedPageNoticeHostState();
}

class _ClosedPageNoticeHostState extends ConsumerState<ClosedPageNoticeHost> {
  late final ClosedPageNotices _notices = ref.read(closedPageNoticesProvider);

  @override
  void initState() {
    super.initState();
    _notices.addListener(_held);
  }

  @override
  void dispose() {
    _notices.removeListener(_held);
    super.dispose();
  }

  // Held while the router redirects: said after the frame that draws the
  // landing page, from the navigator, whose messenger every page shares.
  void _held() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _say());
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _say() {
    final at = widget.router.routerDelegate.navigatorKey.currentContext;
    if (!mounted || at == null || !at.mounted) return;
    final reason = _notices.take();
    if (reason == null) return;
    final l10n = at.l10n;
    AppSnack.info(
      at,
      switch (reason) {
        RouteRefusal.notOpen => l10n.closedPageNotOpen,
        RouteRefusal.switchedOff => l10n.closedPageSwitchedOff,
      },
      replace: true,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
