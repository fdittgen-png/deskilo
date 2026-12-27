// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../providers/test_side_providers.dart';

/// The line before the switch that publishes the page of [workspaceId], where that is a test business: publishing it is
/// allowed, and everybody will see it. Nothing for a real one.
class PublishTestLine extends ConsumerWidget {
  const PublishTestLine(this.workspaceId, {super.key});

  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(testSideIdsProvider).contains(workspaceId)) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('publish-test-line'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(context.l10n.portalTestPublish),
    );
  }
}
