// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp group offered to a new member beside the first steps.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/routes.dart';
import '../../members/domain/whatsapp_group.dart';
import '../../members/providers/whatsapp_group_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';

/// A group to go to: its name and the address of its page, the one its QR code names.
typedef FirstGroup = ({String name, String address});

/// The first of [groups] while the person is in none of them; null once they said that they are in one.
MyWhatsappGroup? _firstGroupOf(List<MyWhatsappGroup> groups) => groups.any((group) => group.joined) ? null : groups.firstOrNull;

/// The group of the business the person is in now. Null without one, while it is being read, and when the read failed: the first steps
/// then stand as they are without it.
final firstGroupProvider = Provider.autoDispose<FirstGroup?>((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration)) return null;
  final workspaceId = ref.watch(currentWorkspaceProvider.select((workspace) => workspace.value?.id));
  if (workspaceId == null) return null;
  final group = switch (ref.watch(myWhatsappGroupsProvider(workspaceId))) {
    AsyncData(:final value) => _firstGroupOf(value),
    _ => null,
  };
  return group == null ? null : (name: group.name, address: Routes.whatsappGroupOf(group.id, workspaceId: workspaceId));
}, name: 'firstGroupProvider');
