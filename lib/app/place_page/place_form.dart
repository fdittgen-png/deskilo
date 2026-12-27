// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens a form from the page of a place once what the form needs is read; a read that fails is said and opens nothing.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/trace/guarded.dart';
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// Reads [provider] for the business and gives its answer to [open].
Future<void> withRead<T>(
  BuildContext context,
  WidgetRef ref,
  FutureProvider<T> Function(String workspaceId) provider,
  Future<void> Function(Workspace workspace, T answer) open,
) async {
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  // listened to while it is read, so that nothing lets the read go halfway
  final held = ref.listenManual(provider(workspace.id), (_, _) {});
  T? answer;
  try {
    final read = await runGuarded(
      context,
      domain: 'workspace',
      message: 'read for the form of a place failed',
      errorText: context.l10n.readStateFailed,
      action: () async => answer = await ref.read(provider(workspace.id).future),
    );
    if (!read || !context.mounted) return;
  } finally {
    held.close();
  }
  await open(workspace, answer as T);
}
