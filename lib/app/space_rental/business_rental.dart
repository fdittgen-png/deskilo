// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way to the one form that rents a place or a whole site to a customer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/work_hours.dart';
import '../../core/ui/form_kit.dart';
import '../../features/reservations/presentation/widgets/space_rent_out.dart';
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'rentals_to_come.dart';

/// What renting out is, and the button that opens its form for [workspace].
class BusinessRental extends ConsumerWidget {
  const BusinessRental({required this.workspace, super.key});

  final Workspace workspace;

  /// Opens the form; what was rented shows among the rentals to come.
  Future<void> _rentOut(BuildContext context, WidgetRef ref, RentalBusiness business) async {
    await RentOutTask(business: business).open(context);
    if (context.mounted) ref.invalidate(rentalsToComeProvider(workspace.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final RentalBusiness business = (
      id: workspace.id, name: workspace.name, timezone: workspace.timezone, currency: workspace.currencyCode,
      granularity: ref.watch(bookingGranularityProvider).value?.wireName,
      hours: ref.watch(workHoursProvider).value ?? WorkHours.defaults, // empty-ok: default hours bound a half day, as on the place's own sheet
    );
    return Card.outlined(child: Padding(
      padding: AppSpacing.mdAll,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          onPressed: () => _rentOut(context, ref, business),
        ),
      ]),
    ));
  }
}
