// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 -- Discover's way into the availability search, while the installation offers it: the businesses listed are
// the ones asked.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/instance_providers.dart';
import '../domain/public_workspace.dart';
import '../providers/availability_search_providers.dart';

class AvailabilitySearchAction extends ConsumerWidget {
  const AvailabilitySearchAction({super.key, required this.listed});

  /// The businesses Discover lists now.
  final List<PublicWorkspace> listed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(
      installationFeatureOnProvider(WorkspaceFeature.availabilitySearch),
    )) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('discover-availability'),
      tooltip: context.l10n.availabilitySearchAction,
      icon: const Icon(Icons.event_available),
      onPressed: () {
        ref.read(availabilityHostsProvider.notifier).listed(listed);
        unawaited(context.push(Routes.discoverAvailability));
      },
    );
  }
}
