// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of renting out: the way to the one form that rents a place or a whole site to a customer, and to the lease of
// a tenant.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/work_hours.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/presentation/widgets/premises_lease_sheet.dart';
import '../../features/reservations/presentation/widgets/space_rent_out.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// What the business open now can do with its rooms: rent one out, and record a tenant's lease where leases are kept.
class BusinessRental extends ConsumerWidget {
  const BusinessRental({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(currentWorkspaceProvider).value;
    if (ws == null) return const SizedBox.shrink();
    final l = context.l10n;
    final permissions = ref.watch(myPermissionsProvider);
    final lease = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.premisesLease) &&
        permissions.any((p) => p.wireName == 'manageLease');
    final RentalBusiness business = (
      id: ws.id, name: ws.name, timezone: ws.timezone, currency: ws.currencyCode,
      granularity: ref.watch(bookingGranularityProvider).value?.wireName,
      hours: ref.watch(workHoursProvider).value ?? WorkHours.defaults, // empty-ok: default hours bound a half day, as on the place's own sheet
    );
    return ListView(children: [
      Card.outlined(child: Padding(padding: AppSpacing.mdAll, child: _rentOut(context, business))),
      if (lease)
        Card.outlined(child: ListTile(
          key: const ValueKey('business-rental-tenant'),
          leading: const Icon(Icons.apartment_outlined),
          title: Text(l.leaseTitle),
          subtitle: Text(l.leaseAdd),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showPremisesLeaseSheet(context, ws.id, currencyCode: ws.currencyCode, canManage: true,
              canMatch: permissions.any((p) => p.wireName == 'managePurchases')),
        )),
    ]);
  }

  /// What renting out is, and the button that opens its form.
  Widget _rentOut(BuildContext context, RentalBusiness business) {
    final l = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.key_outlined),
        title: Text(l.featureSpaceRentalTitle, style: Theme.of(context).textTheme.titleLarge),
        subtitle: Text(l.spaceRentalPageHint),
      ),
      const FormGap(),
      FilledButton.icon(
        key: const ValueKey('business-rental-start'),
        icon: const Icon(Icons.key_outlined),
        label: Text(l.spaceRentalRentOut),
        onPressed: () => unawaited(RentOutTask(business: business).open(context)),
      ),
    ]);
  }
}
