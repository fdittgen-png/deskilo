// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of the route policy for a business that has moved to another server: pure, over the facts the router collects.
import '../core/navigation/routes.dart' show Routes;
import '../features/mcp/providers/business_moved_providers.dart' show MovedFact;
import 'route_policy.dart';

/// The page of a business that has moved, before the pages of the business and before the waiting room; the owner's pages of the move
/// and of the old records stay open beside it. Null: the move decides nothing.
RouteDecision? movedGate(RouteFacts facts, String path) {
  final atMoved = path == Routes.businessMoved;
  if (facts.space == SpaceFact.none && facts.membership != MembershipFact.pending) return null;
  return switch (facts.moved) {
    MovedFact.pageFirst when atMoved || path == Routes.businessMove || path == Routes.oldRecords => const RouteDecision.stay(),
    MovedFact.pageFirst => const RouteDecision.go(Routes.businessMoved, RouteReason.businessMoved),
    MovedFact.here when atMoved => RouteDecision.go(facts.home, RouteReason.notMoved),
    _ when atMoved => const RouteDecision.stay(),
    _ => null,
  };
}
