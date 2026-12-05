// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the way to What I hold, from My finances and from Classes: shown only while the business's
// session passes are on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;

class SessionHoldingsButton extends ConsumerWidget {
  const SessionHoldingsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    if (!features.contains(WorkspaceFeature.sessions) || !features.contains(WorkspaceFeature.sessionPasses)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('session-holdings-open'),
      tooltip: context.l10n.sessionHoldingsTitle,
      icon: const Icon(Icons.confirmation_number_outlined),
      onPressed: () => context.push(Routes.sessionHoldings),
    );
  }
}
