// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page the QR code of a WhatsApp group leads to.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/members/presentation/screens/whatsapp_group_page.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The page of one group: open to whoever is signed in. The code can name another business than the open one, so the functions of the
/// open one do not decide: the server says each time whether the business has the function on and the group is meant for the person.
GoRoute whatsappGroupRoute(RouteEnv env) => GoRoute(
  path: Routes.whatsappGroup,
  redirect: env.guard(const RouteAccess()),
  builder: (context, state) => WhatsappGroupPage(
    groupId: state.pathParameters['groupId'] ?? '',
    workspaceId: state.pathParameters['workspaceId'] ?? '',
  ),
);
