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
import '../../../core/ui/board/board_tools.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/instance_providers.dart';
import '../domain/public_workspace.dart';
import '../providers/availability_search_providers.dart';

/// The tool that asks the businesses [listed] now for a free place; null where the installation does not offer it.
BoardTool? availabilitySearchTool(BuildContext context, WidgetRef ref, {required List<PublicWorkspace> listed}) =>
    ref.watch(installationFeatureOnProvider(WorkspaceFeature.availabilitySearch))
    ? BoardTool.keyed(
        key: const ValueKey('discover-availability'),
        icon: Icons.event_available_outlined,
        label: context.l10n.availabilitySearchAction,
        onPressed: () {
          ref.read(availabilityHostsProvider.notifier).listed(listed);
          unawaited(context.push(Routes.discoverAvailability));
        },
      )
    : null;
