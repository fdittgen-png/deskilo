// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from the settings of a business to its move to another server.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';

/// Opens the page of the move. Only the owner sees it, and only while the business works with other servers.
class BusinessMoveRow extends ConsumerWidget {
  const BusinessMoveRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open =
        (ref.watch(myMemberProvider).settled?.isOwner ?? false) &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.businessesOnOtherServers);
    if (!open) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('business-move-row'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.local_shipping_outlined),
      title: Text(l10n.businessMoveTitle),
      subtitle: Text(l10n.businessMoveRowHint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(context.push(Routes.businessMove)),
    );
  }
}
