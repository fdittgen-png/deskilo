// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of client records: what is due today or on a later day, what a person has to look at first, the choice
// with its question, and what became of each record. Nothing is chosen beforehand and nothing goes by itself. While the
// outcome of a disposal is not known the page says so and offers nothing but to ask for it again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation/routes.dart';
import '../core/state/settled_value.dart';
import '../core/theme/app_spacing.dart';
import '../core/ui/async_read_body.dart';
import '../core/ui/loading_view.dart';
import '../features/members/presentation/widgets/client_record_disposal_body.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'route_access.dart';

/// The page of the disposal, for whoever administers the client records of the selected business.
class ClientRecordDisposalPage extends ConsumerWidget {
  const ClientRecordDisposalPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(currentWorkspaceProvider);
    final workspace = read.settled;
    if (workspace != null) {
      final maySetPolicies =
          ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.privacyRecords) &&
          mayOpen(Routes.settingsRetentionPolicies, ref.watch(myPermissionsProvider));
      return ClientRecordDisposalBody(
        key: ValueKey('record-disposal-of-${workspace.id}'),
        workspaceId: workspace.id,
        timezone: workspace.timezone,
        onPolicies: maySetPolicies ? () => context.push(Routes.settingsRetentionPolicies) : null,
      );
    }
    return Scaffold(
      appBar: disposalPageBar(context),
      body: switch (read) {
        AsyncError(:final error, isLoading: false) => Padding(
          padding: AppSpacing.gutterAll,
          child: ReadFailureBanner(error: error, onRetry: () => ref.invalidate(currentWorkspaceProvider)),
        ),
        _ => const LoadingView(),
      },
    );
  }
}
