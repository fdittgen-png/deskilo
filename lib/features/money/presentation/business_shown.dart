// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/failure/action_stopped.dart';
import '../providers/money_workspace_seam.dart' show currentWorkspaceProvider;

/// Whether the page of [ref] is still there and shows the business [workspaceId], the
/// one a record belongs to. Asked after every wait of an action that makes a
/// document from that record: what it reads next is the shown business's.
bool showsBusiness(WidgetRef ref, String workspaceId) =>
    ref.context.mounted && ref.read(currentWorkspaceProvider).value?.id == workspaceId;

/// Ends the action without a word, and without a file, where [showsBusiness]
/// is false. For what answers a document: an empty one could be sent or kept.
void stopUnlessShown(WidgetRef ref, String workspaceId) {
  if (!showsBusiness(ref, workspaceId)) {
    throw const ActionStopped('the page or the business of the document is no longer shown');
  }
}
