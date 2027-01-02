// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who opens the page of the decisions and alerts: whoever uses the messages, whoever administers the business, and
// whoever has a decision waiting. The bell, the links and the address ask the same question, so none of them leads to a
// page that turns the person away.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import 'event_providers.dart';

/// Whether the person opens the page of the decisions in the open business.
final opensDecisionsProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.useMessages) ||
      (ref.watch(myMemberProvider).value?.canAdminister ?? false) ||
      (ref.watch(myPendingEventsProvider).value?.isNotEmpty ?? false),
  name: 'opensDecisionsProvider',
);
