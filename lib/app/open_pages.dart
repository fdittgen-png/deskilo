// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The router's parts as the app hands them to Flutter, with a parser that
// leaves the open pages as they are when only the window has changed.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:go_router/go_router.dart';

import 'resume_places.dart';
import 'router.dart';
import 'routes/one_of_each_frame.dart';

/// What the app gives Flutter's Router: the parts of its [GoRouter], the
/// parser replaced by [_OpenPagesParser]. Kept, one for each router: Router
/// takes a new parser for a new start and drops what it was doing.
final appRouterConfigProvider = Provider<RouterConfig<RouteMatchList>>(
  (ref) => openPagesConfig(
    ref.watch(routerProvider),
    onRead: ref.watch(resumeKeeperProvider).reads,
  ),
);

/// The parts of [router] with an [_OpenPagesParser] for its parser, which
/// tells [onRead] every address it reads.
@visibleForTesting
RouterConfig<RouteMatchList> openPagesConfig(
  GoRouter router, {
  ValueChanged<RouteInformation>? onRead,
}) => RouterConfig(
  routeInformationProvider: router.routeInformationProvider,
  routeInformationParser: _OpenPagesParser(router, onRead),
  routerDelegate: router.routerDelegate,
  backButtonDispatcher: router.backButtonDispatcher,
);

/// Answers Router with the pages that are open when it asks about its own
/// report of them.
///
/// Router does so whenever its window changes: the desk is drawn around it, or
/// a redirect looked at a size that is now another. Read from the report, the
/// open pages would come back as new ones: whoever waits for the answer of a
/// page they opened never hears it, and a redirect, asked again, may close the
/// page under an open form. Nobody went anywhere, so what is open stays.
///
/// An address from outside (a link, the browser's Back) is read by the router
/// as ever, and what the app wants asked again goes through `reaskRedirect`.
class _OpenPagesParser extends RouteInformationParser<RouteMatchList> {
  /// The parser for the pages of one router.
  _OpenPagesParser(this._router, this._onRead);

  final GoRouter _router;

  /// Hears each address before its page and the redirects on the way there
  /// are worked out.
  final ValueChanged<RouteInformation>? _onRead;

  /// The open pages for a report made here, else what the router reads.
  @override
  Future<RouteMatchList> parseRouteInformationWithDependencies(
    RouteInformation routeInformation,
    BuildContext context,
  ) {
    final open = _router.routerDelegate.currentConfiguration;
    if (routeInformation is _OpenPagesReport && open.isNotEmpty) {
      return SynchronousFuture(open);
    }
    _onRead?.call(routeInformation);
    return _router.routeInformationParser
        .parseRouteInformationWithDependencies(routeInformation, context)
        .then(oneOfEachFrame);
  }

  /// The router's report of [configuration], marked as made here.
  @override
  RouteInformation? restoreRouteInformation(RouteMatchList configuration) {
    final report = _router.routeInformationParser.restoreRouteInformation(
      configuration,
    );
    return report == null ? null : _OpenPagesReport(report);
  }
}

/// A report of the open pages that never left the app: the browser hands back
/// an address of its own making, never this one.
class _OpenPagesReport extends RouteInformation {
  /// The same address and state as [report].
  _OpenPagesReport(RouteInformation report)
    : super(uri: report.uri, state: report.state);
}
