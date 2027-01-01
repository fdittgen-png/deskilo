// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The router's parts as the app hands them to Flutter, with a parser that
// leaves the open pages as they are when only the window has changed.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:go_router/go_router.dart';

import '../core/looking_around/look_providers.dart';
import '../core/navigation/routes.dart';
import '../features/auth/providers/auth_providers.dart';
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
    looking: ref.watch(lookingAroundProvider),
    afterLook: () => ref.read(authStateProvider).value == null ? Routes.look : Routes.meSpaces,
  ),
);

/// The parts of [router] with an [_OpenPagesParser] for its parser, which
/// tells [onRead] every address it reads. [looking] marks the pages of a visit
/// to the made-up businesses; met by the browser's Back in the person's own
/// app, where the same address is a page of theirs, one opens [afterLook].
@visibleForTesting
RouterConfig<RouteMatchList> openPagesConfig(
  GoRouter router, {
  ValueChanged<RouteInformation>? onRead,
  bool looking = false,
  String Function()? afterLook,
}) => RouterConfig(
  routeInformationProvider: router.routeInformationProvider,
  routeInformationParser: _OpenPagesParser(router, onRead, looking: looking, afterLook: afterLook),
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
  _OpenPagesParser(this._router, this._onRead, {required this.looking, this.afterLook});

  final GoRouter _router;

  /// Hears each address before its page and the redirects on the way there
  /// are worked out.
  final ValueChanged<RouteInformation>? _onRead;

  /// Whether the pages are those of a visit.
  final bool looking;

  /// Where a page of a visit leads once the visit is left.
  final String Function()? afterLook;

  /// What the browser keeps with the address of a page of a visit.
  static const _lookMark = 'look';

  /// [asked], or the way out of a visit that was left.
  RouteInformation _ofThisApp(RouteInformation asked) => switch (asked.state) {
    final Map<Object?, Object?> kept when !looking && kept[_lookMark] == true =>
      RouteInformation(uri: Uri.parse(afterLook?.call() ?? Routes.look)),
    _ => asked,
  };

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
    final asked = _ofThisApp(routeInformation);
    final inside = _router.routerDelegate.navigatorKey.currentContext;
    // the way out takes the place of the visit's page, or Back would end on it for ever
    if (!identical(asked, routeInformation) && inside != null) Router.neglect(inside, () {});
    _onRead?.call(asked);
    return _router.routeInformationParser
        .parseRouteInformationWithDependencies(asked, context)
        .then(oneOfEachFrame);
  }

  /// The router's report of [configuration], marked as made here.
  @override
  RouteInformation? restoreRouteInformation(RouteMatchList configuration) {
    final report = _router.routeInformationParser.restoreRouteInformation(
      configuration,
    );
    if (report == null) return null;
    return _OpenPagesReport(switch (report.state) {
      final Map<Object?, Object?> kept when looking =>
        RouteInformation(uri: report.uri, state: {...kept, _lookMark: true}),
      _ => report,
    });
  }
}

/// A report of the open pages that never left the app: the browser hands back
/// an address of its own making, never this one.
class _OpenPagesReport extends RouteInformation {
  /// The same address and state as [report].
  _OpenPagesReport(RouteInformation report)
    : super(uri: report.uri, state: report.state);
}
