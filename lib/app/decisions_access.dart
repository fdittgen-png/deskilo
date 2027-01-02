// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who opens the page of the decisions and alerts: whoever uses the messages, whoever administers the business, and
// whoever has a decision waiting. The bell, the links and the address ask the same question, so none of them leads to a
// page that turns the person away.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/settled_value.dart';
import '../features/events/providers/event_providers.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Whether the person opens the page of the decisions in the open business.
final opensDecisionsProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.useMessages) ||
      (ref.watch(myMemberProvider).settled?.canAdminister ?? false) ||
      (ref.watch(myPendingEventsProvider).settled?.isNotEmpty ?? false),
  name: 'opensDecisionsProvider',
);
