// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the customer quotes' routes: the list, one quote and its
// editor (`new` for a new quote). One feature (customerQuotes) guards all
// three; the server still decides who may act.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import '../../features/money/presentation/screens/customer_quote_editor_screen.dart';
import '../../features/money/presentation/screens/customer_quote_screen.dart';
import '../../features/money/presentation/screens/customer_quotes_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the customerQuotes feature.
List<RouteBase> customerQuoteRoutes(RouteEnv env) {
  final guard = env.guard(
    const RouteAccess(features: [WorkspaceFeature.customerQuotes], to: '/money'),
  );
  return [
    GoRoute(
      path: '/money/quotes',
      onExit: leaveRecord,
      redirect: guard,
      builder: (context, state) => const CustomerQuotesScreen(),
      // #4795 -- a quote is a child of its list: beside it on a large window,
      // a page of its own over it below that
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          redirect: guard,
          pageBuilder: (context, state) => recordPage(context, state, (id) => CustomerQuoteScreen(quoteId: id)),
        ),
      ],
    ),
    GoRoute(
      path: '/money/quotes/:id/edit',
      redirect: guard,
      onExit: (_, _) => LeaveGuards.mayLeave(), // #4817 any way out asks as Back does
      builder: (context, state) =>
          CustomerQuoteEditorScreen(
            quoteId: state.pathParameters['id']!,
            showMissing: Routes.showsMissing(state.uri),
            customerId: state.uri.queryParameters[customerQuery],
          ),
    ),
  ];
}
