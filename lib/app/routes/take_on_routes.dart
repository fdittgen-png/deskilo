// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The addresses of "Bring data from a file" and of one file, under the Master data page; router.dart composes the list.
import 'package:flutter/foundation.dart' show ValueKey, visibleForTesting;
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/take_on/domain/take_on_kind.dart';
import '../../features/take_on/presentation/take_on_file_screen.dart';
import '../../features/take_on/presentation/take_on_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../not_found/not_found_page.dart';
import '../route_access.dart';
import '../route_env.dart';
import '../take_on_wiring.dart';

/// Who may bring data from a file: whoever may bring at least one kind, while the function is on.
@visibleForTesting
final takeOnAccess = RouteAccess(
  features: const [WorkspaceFeature.dataTakeOn],
  when: (c) => takeOnKindsFor(c.enabledFeatures, c.permissions).isNotEmpty,
  to: Routes.settingsMasterData,
);

/// The id of a file in its address.
const _idParam = 'id';

/// The routes of the feature take_on.
List<RouteBase> takeOnRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.takeOn,
    redirect: env.guard(takeOnAccess),
    builder: (context, state) =>
        TakeOnScreen(inSight: TakeOnKind.values.asNameMap()[state.uri.queryParameters[TakeOnScreen.kindQuery]]),
  ),
  GoRoute(
    path: '${Routes.takeOn}/:$_idParam',
    redirect: env.guard(takeOnAccess),
    builder: (context, state) {
      final id = state.pathParameters[_idParam]!;
      return TakeOnFileScreen(
        key: ValueKey('take-on-file-$id'),
        fileId: id,
        missing: NotFoundPage(address: state.uri.toString()),
      );
    },
  ),
];
