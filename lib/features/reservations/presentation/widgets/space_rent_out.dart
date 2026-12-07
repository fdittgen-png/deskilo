// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 5 -- "Rent out" from an office's or a level's booking flow: the period is picked as any booking's, then a
// task names the billing customer, shows the place's prices and rents it out. The server books the place for the
// customer and charges the cheapest total of its prices; a refusal is said in words and keeps what was chosen.
// Offered to who manages billing, with the rental and the billing customers on.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../money/domain/billing_customer.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/presentation/rental/rental_words.dart';
import '../../../money/providers/billing_customer_providers.dart';
import '../../../money/providers/space_rental_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import 'booking_range_text.dart';
import 'booking_sheet.dart';

/// The "Rent out" button of an office's or a level's sheet; nothing where renting out is not offered.
class SpaceRentOutButton extends ConsumerWidget {
  const SpaceRentOutButton({
    super.key,
    this.officeId,
    this.levelId,
    required this.title,
    required this.initial,
  });

  final String? officeId;
  final String? levelId;
  final String title;
  final ({DateTime start, DateTime end}) initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final may = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling);
    if (!features.contains(WorkspaceFeature.spaceRental) || !features.contains(WorkspaceFeature.billingCustomers) || !may) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: const ValueKey('space-rent-out'),
        icon: const Icon(Icons.key_outlined),
        label: Text(context.l10n.spaceRentalRentOut),
        onPressed: () => unawaited(_start(context, ref)),
      ),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final choice = await showAppSheet<BookingChoice>(
      context: context,
      isScrollControlled: true,
      builder: (context) => BookingSheet(
        seatName: title,
        now: ref.read(clockProvider).now(),
        timezone: workspace.timezone,
        resourceContext: [workspace.name],
        start: initial.start,
        initialEnd: initial.end,
        cap: null,
        capped: false,
        walkUp: false,
        allowSeries: false,
      ),
    );
    if (choice == null || !context.mounted) return;
    await RentOutTask(
      workspaceId: workspace.id,
      officeId: officeId,
      levelId: levelId,
      title: title,
      startsAt: choice.start,
      endsAt: choice.end,
    ).open(context);
  }
}

/// The rental of one place for a period: the customer, the place's prices, Rent out.
class RentOutTask extends ConsumerStatefulWidget {
  const RentOutTask({
    super.key,
    required this.workspaceId,
    this.officeId,
    this.levelId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
  });

  final String workspaceId;
  final String? officeId;
  final String? levelId;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;

  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<RentOutTask> createState() => _RentOutTaskState();
}

class _RentOutTaskState extends ConsumerState<RentOutTask> {
  /// One request for this rental: a retry after a lost answer is answered once.
  final _requestId = newRequestId();
  String? _customer;

  Future<String?> _rent() async {
    final l10n = context.l10n;
    final customer = _customer!;
    final outcome = await ref.read(spaceRentalsProvider).rent(
      widget.workspaceId,
      requestId: _requestId,
      customerId: customer,
      officeId: widget.officeId,
      levelId: widget.levelId,
      startsAt: widget.startsAt,
      endsAt: widget.endsAt,
    );
    switch (outcome) {
      case CommandDone():
        final name = (ref.read(billingCustomersProvider(widget.workspaceId)).value ?? const <BillingParty>[])
            .where((c) => c.subjectId == customer)
            .map((c) => c.displayName)
            .firstOrNull;
        if (mounted) AppSnack.success(context, l10n.spaceRentalDone(name ?? ''));
        return null;
      case CommandRefused(:final refusal):
        return rentalRefusalText(l10n, refusal);
      case CommandHeld() || CommandUnreached():
        return l10n.bookChartRefused;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final customers = [
      for (final c in ref.watch(billingCustomersProvider(widget.workspaceId)).value ?? const <BillingParty>[])
        if (!c.archived) c,
    ];
    final currency = ref.watch(currentWorkspaceProvider).value?.currencyCode;
    final place = widget.officeId ?? widget.levelId!;
    final prices = [
      for (final f in ref.watch(spaceRentalFeesProvider(widget.workspaceId)).value ?? const <SpaceRentalFee>[])
        if (f.of(place)) format.moneyIn(currency).formatMinor(f.feeCents),
    ];
    return AppFormSheet(
      title: l10n.spaceRentalTaskTitle(widget.title),
      submitLabel: l10n.spaceRentalRentOut,
      submitKey: const ValueKey('space-rent-out-confirm'),
      validate: () => {if (_customer == null) 'customer': l10n.spaceRentalCustomerGone},
      onSubmit: _rent,
      builder: (context, refresh) => [
        Text(
          bookingRangeText(context, format, l10n, widget.startsAt, widget.endsAt),
          key: const ValueKey('space-rent-out-period'),
        ),
        const FormGap(),
        AppDropdownField<String>(
          key: const ValueKey('space-rent-out-customer'),
          fieldKey: 'customer',
          label: l10n.billingCustomersTitle,
          value: _customer,
          items: [for (final c in customers) (c.subjectId, c.displayName)],
          onChanged: (id) {
            _customer = id;
            refresh();
          },
        ),
        const FormGap(),
        Text(prices.isEmpty ? l10n.spaceRentalFeesNone : '${l10n.spaceRentalPricesHint} ${prices.join(' · ')}'),
      ],
    );
  }
}
