// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4821 — every path the router registers has its owner in the
// route-ownership map (lib/app/route_ownership.dart): a route shown on the
// desk names the place that owns it (`RouteRule.place`, the entry the menu
// highlights and the breadcrumb names); a route off the desk (Me, the account,
// a public page, the kiosk) says so by its chrome, and owns no place. Read
// from the live GoRouter, as route_policy_registry_test.dart reads it.
import 'package:deskilo/app/route_classes.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/router_paths.dart';

/// What is wrong with [path]'s owner, or null when it has the one it needs.
String? _problemOf(String path) {
  final rule = matchRoute(path);
  if (rule == null) return '$path (no rule)';
  final desk = rule.chrome == RouteChrome.desk;
  if (desk && rule.place == null) return '$path (on the desk, no place)';
  if (!desk && rule.place != null) {
    return '$path (off the desk, yet placed on ${rule.place})';
  }
  return null;
}

void main() {
  testWidgets('every router path has an owner in the map', (tester) async {
    final app = await bootRouter(tester);
    final paths = registeredRoutePaths(app.router.configuration.routes)
        .toSet()
        .toList()
      ..sort();
    expect(paths, containsAll(['/money/quotes', '/calendar', '/till']));
    final ownerless = [
      for (final path in paths) ?_problemOf(path),
    ];
    expect(
      ownerless,
      isEmpty,
      reason: 'Give each route its owner in lib/app/route_classes.dart: '
          '`place:` (the menu entry or group it sits under) for a desk route, '
          'none for a route off the desk.',
    );
  });
}
