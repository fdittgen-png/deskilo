// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../domain/public_workspace.dart';
import '../providers/directory_providers.dart';
import 'public_read_refusal.dart';

/// What was kept of a place is never shown as if it had been read afresh: that its source did not answer is said over it.
class PublicProfileRefreshNotice extends ConsumerWidget {
  const PublicProfileRefreshNotice({super.key, required this.workspace, required this.state});

  final PublicWorkspace workspace;
  final AsyncValue<PublicWorkspace?>? state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = state;
    // while it is read again a thin line under the head of the page says so
    if (current == null || current.isLoading || !current.hasError) return const SizedBox.shrink();
    return ReadFailureBanner(
      key: const ValueKey('public-profile-refresh-notice'),
      error: current.error!,
      refusal: publicReadRefusal(context.l10n, current.error!),
      retryKey: const ValueKey('public-profile-retry'),
      onRetry: () => ref.invalidate(
        publicWorkspaceDetailProvider(workspace.source, workspace.key, workspace.id),
      ),
    );
  }
}
