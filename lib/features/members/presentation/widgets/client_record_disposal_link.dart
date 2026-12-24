// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line that leads to the disposal of client records, on the pages where whoever administers them works: the members
// and the privacy desk. Nobody else sees it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// Opens the disposal of client records; nothing without the right or while the client records are off.
class ClientRecordDisposalLink extends ConsumerWidget {
  const ClientRecordDisposalLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown =
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.clientRecords) &&
        ref.watch(myPermissionsProvider).contains(WorkspacePermission.administerClientRecords);
    if (!shown) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('record-disposal-link'),
      leading: const Icon(Icons.auto_delete_outlined),
      title: Text(l10n.recordDisposalTitle),
      subtitle: Text(l10n.recordDisposalLink),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.membersRecordDisposal),
    );
  }
}
