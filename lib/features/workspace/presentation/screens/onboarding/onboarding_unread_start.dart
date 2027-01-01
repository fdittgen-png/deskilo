// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The row of a start that was chosen while the configurations it is one of are not read: a kept creation comes back before
// them, or without them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/ui/async_read_body.dart';
import '../../../providers/workspace_providers.dart';

/// Says that the chosen start stands although its name is not read, and reads the configurations again after a failure.
/// Nothing once they are read: the start has a row of its own then.
class OnboardingUnreadStart extends ConsumerWidget {
  const OnboardingUnreadStart({super.key, required this.change});

  /// The way back to the page where the start is chosen.
  final Widget change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(workspaceTemplatesProvider);
    if (read.hasValue) return const SizedBox.shrink();
    final error = read.error;
    return Column(
      key: const ValueKey('onboarding-confirm-start-unread'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.grid_view_outlined),
          title: Text(l10n.onboardingStepStart),
          subtitle: error == null ? Text(l10n.onboardingPlansLoading) : null,
          trailing: change,
        ),
        if (error != null) ReadFailureBanner(error: error, onRetry: () => ref.invalidate(workspaceTemplatesProvider)),
      ],
    );
  }
}
