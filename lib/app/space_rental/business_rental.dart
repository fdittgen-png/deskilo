// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/failure/app_failure.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/ids/request_id.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/work_hours.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/application/space_rentals.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/presentation/widgets/premises_lease_sheet.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/reservations/presentation/widgets/booking_sheet.dart';
import '../../features/reservations/presentation/widgets/space_rent_out.dart';
import '../../features/workspace/domain/site.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'rentable_places.dart' show RentablePlace;

typedef _Building = ({String id, String label, Map<String, String> levels});

/// The sites of [sites] that have levels, each with its levels; a level without a site belongs to the default one.
List<_Building> _buildingsOf(List<Site> sites, List<Level> levels) => [
  for (final site in sites)
    if ({
      for (final level in levels)
        if (level.siteId == site.id || (level.siteId == null && site.isDefault)) level.id: level.name,
    } case final floors when floors.isNotEmpty)
      (id: site.id, label: site.name, levels: floors),
];

String _placeKey(RentablePlace p) => '${p.place.kind.wire}/${p.place.id}';

String _siteKey(_Building b) => 'site/${b.id}';

class BusinessRental extends ConsumerStatefulWidget {
  const BusinessRental({required this.places, super.key});
  final List<RentablePlace> places;

  @override
  ConsumerState<BusinessRental> createState() => _BusinessRentalState();
}

class _BusinessRentalState extends ConsumerState<BusinessRental> {
  String? selection;

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(currentWorkspaceProvider).value;
    if (ws == null) return const SizedBox.shrink();
    final l = context.l10n;
    final permissions = ref.watch(myPermissionsProvider);
    final lease = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.premisesLease) &&
        permissions.any((p) => p.wireName == 'manageLease');
    final RentalBusiness business = (
      id: ws.id, name: ws.name, timezone: ws.timezone, currency: ws.currencyCode,
      granularity: ref.watch(bookingGranularityProvider).value?.wireName,
      hours: ref.watch(workHoursProvider).value ?? WorkHours.defaults, // empty-ok: default hours bound the booking sheet, as on the place's own sheet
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

  /// The places and whole sites this business rents out, the one chosen and its way to rent it.
  Widget _rentOut(BuildContext context, RentalBusiness business) {
    final l = context.l10n;
    final sites = ref.watch(sitesProvider).value;
    final levels = ref.watch(levelsProvider).value;
    final repository = ref.watch(spaceRentalRepositoryProvider);
    final buildings = sites != null && levels != null && repository is SiteRentalRepository
        ? _buildingsOf(sites, levels)
        : const <_Building>[];
    final options = <String, String>{
      for (final b in buildings) _siteKey(b): '${l.spaceRentalWholeSite} · ${b.label}',
      for (final p in widget.places) _placeKey(p): p.path,
    };
    final picked = widget.places.where((p) => _placeKey(p) == selection).firstOrNull;
    final building = buildings.where((b) => _siteKey(b) == selection).firstOrNull;
    final start = ref.watch(clockProvider).now().add(const Duration(hours: 1));
    final end = start.add(const Duration(hours: 1));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.key_outlined),
        title: Text(l.featureSpaceRentalTitle, style: Theme.of(context).textTheme.titleLarge),
        subtitle: Text(l.billingCustomersTitle),
      ),
      const FormGap(),
      if (options.isEmpty) Text(l.spaceRentalBadPlace) else
        AppDropdownField<String>(
          key: const ValueKey('business-rental-place'),
          label: l.spaceRentalPlaceToRent,
          value: options.containsKey(selection) ? selection : null,
          items: [for (final e in options.entries) (e.key, e.value)],
          onChanged: (v) => setState(() => selection = v),
        ),
      const FormGap(),
      if (picked != null)
        SpaceRentOutButton(place: picked.place, title: picked.path, offered: true,
            initial: (start: start, end: end), business: business),
      if ((building, repository) case (final building?, final SiteRentalRepository sites)) ...[
        Text(building.levels.values.join(' · ')),
        const FormGap(),
        FilledButton.icon(
          key: const ValueKey('business-rental-site'),
          onPressed: () => _rent(context, business, building, sites, (start: start, end: end)),
          icon: const Icon(Icons.apartment_outlined),
          label: Text(l.spaceRentalRentOut),
        ),
      ],
    ]);
  }

  Future<void> _rent(BuildContext context, RentalBusiness business, _Building building,
      SiteRentalRepository repository, ({DateTime start, DateTime end}) initial) async {
    final (:start, :end) = initial;
    final choice = await showAppSheet<BookingChoice>(
      context: context, isScrollControlled: true,
      builder: (_) => BookingSheet(
        seatName: building.label, now: ref.read(clockProvider).now(), timezone: business.timezone,
        resourceContext: [business.name], start: start, initialEnd: end, cap: null, capped: false,
        walkUp: false, allowSeries: false,
      ),
    );
    if (choice == null || !context.mounted) return;
    final l = context.l10n;
    final format = businessClockFormatOf(context);
    final request = newRequestId();
    String? customer;
    try {
      final prices = <String, int>{};
      for (final level in building.levels.keys) {
        final quote = await (repository as SpaceRentalRepository).quote(
          business.id, (kind: RentalPlaceKind.level, id: level), choice.start, choice.end,
        );
        if (!context.mounted) return;
        if (quote == null) {
          AppSnack.error(context, '${building.levels[level]} · ${l.spaceRentalNoFee}');
          return;
        }
        prices[level] = quote.amountMinor;
      }
      if (!context.mounted) return;
      final parties = await ref.read(billingCustomersProvider(business.id).future);
      if (!context.mounted) return;
      final customers = {for (final c in parties) if (!c.archived) c.subjectId: c.displayName};
      if (customers.isEmpty) {
        AppSnack.info(context, l.billingCustomersEmpty);
        return;
      }
      final total = prices.values.fold<int>(0, (a, b) => a + b);
      final totalStyle = Theme.of(context).textTheme.titleLarge;
      final saved = await showAppFormSheet(context, AppFormSheet(
        title: l.spaceRentalTaskTitle(building.label),
        submitLabel: l.spaceRentalRentOut,
        submitKey: const ValueKey('site-rental-confirm'),
        validate: () => {if (customer == null) 'customer': l.quoteChooseCustomer},
        builder: (_, refresh) => [
          Text('${format.dateTime(choice.start)} – ${format.dateTime(choice.end)}'),
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('site-rental-customer'), fieldKey: 'customer',
            label: l.billingCustomersTitle, value: customer,
            items: [for (final e in customers.entries) (e.key, e.value)],
            onChanged: (v) { customer = v; refresh(); },
          ),
          const FormGap(),
          for (final e in prices.entries)
            Text('${building.levels[e.key]} · ${format.money(e.value, currency: business.currency)}'),
          const Divider(),
          Text(format.money(total, currency: business.currency), style: totalStyle),
        ],
        onSubmit: () async {
          final outcome = await rentBuilding(repository, (
            workspaceId: business.id, requestId: request, siteId: building.id,
            customerId: customer!, from: choice.start, to: choice.end, prices: prices,
          ));
          return switch (outcome) {
            CommandDone() => null,
            CommandRefused(:final refusal) => rentalRefusalText(l, refusal, place: building.label, format: format),
            CommandHeld() || CommandUnreached() => l.bookChartRefused,
          };
        },
      ));
      if (saved && context.mounted) AppSnack.success(context, l.spaceRentalDone(customers[customer]!));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('rental', 'a space rental could not be saved', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, l.bookChartRefused);
    }
  }
}
