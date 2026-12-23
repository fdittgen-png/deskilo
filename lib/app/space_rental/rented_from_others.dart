// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the business rents from others: the lease it holds as tenant, and the floors with the rooms it rents. Each opens where
// it is kept, also reached from the purchases.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../features/money/domain/room_level_kind.dart';
import '../../features/money/domain/room_rental.dart';
import '../../features/money/presentation/widgets/premises_lease_sheet.dart';
import '../../features/money/presentation/widgets/rented_rooms_sheet.dart';
import '../../features/money/providers/room_rental_providers.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'rate_card_access.dart';

/// The lease and the rented floors of the business open now, each for whoever keeps it.
class RentedFromOthers extends ConsumerWidget {
  const RentedFromOthers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final on = ref.watch(enabledFeaturesSyncProvider).contains;
    final held = ref.watch(myPermissionsProvider);
    final canMatch = held.contains(WorkspacePermission.managePurchases);
    return ListView(
      children: [
        if (keepsLease(on, held))
          Card.outlined(
            child: ListTile(
              key: const ValueKey('business-rental-tenant'),
              leading: const Icon(Icons.apartment_outlined),
              title: Text(l10n.leaseTitle),
              subtitle: Text(l10n.leaseIntro),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(
                showPremisesLeaseSheet(
                  context,
                  workspace.id,
                  currencyCode: workspace.currencyCode,
                  canManage: true,
                  canMatch: canMatch,
                ),
              ),
            ),
          ),
        if (keepsRentedFloors(on, held))
          Card.outlined(
            child: ListTile(
              key: const ValueKey('rented-floors'),
              leading: const Icon(Icons.meeting_room_outlined),
              title: Text(l10n.spaceRentalRentedFloors),
              subtitle: _RentedFloorNames(workspaceId: workspace.id),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(showRentedRoomsSheet(context, workspace.id, canMatch: canMatch)),
            ),
          ),
      ],
    );
  }
}

/// The names of the floors the business rents; what they are for, while there is none or they cannot be read.
class _RentedFloorNames extends ConsumerWidget {
  const _RentedFloorNames({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rented = [
      for (final level in ref.watch(roomRentalsProvider(workspaceId)).value?.levels ?? const <RoomLevel>[]) // empty-ok: the sheet says a failed read
        if (level.kind == LevelKind.external) level.name,
    ];
    return Text(rented.isEmpty ? context.l10n.roomRentIntro : rented.join(' · '));
  }
}
