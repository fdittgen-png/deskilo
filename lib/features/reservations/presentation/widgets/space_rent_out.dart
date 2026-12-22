// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- "Rent out" from a place's booking flow (a level, an office, a table or a seat): the start is picked as
// any booking's, then a task names the billing customer and the length -- as picked, or a number of hours, half days,
// days, weeks, months or years -- shows where it ends and what it is charged by which line, and rents it out. The
// server books the place for the customer and charges the quote; a refusal is said in words and keeps what was chosen.
// Offered to who manages billing, with the rental and the billing customers on.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/billing_customer.dart';
import '../../../money/domain/price_units.dart';
import '../../../money/domain/rented_floor_refusal_from_json.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/presentation/rental/rental_words.dart';
import '../../../money/providers/billing_customer_providers.dart';
import '../../../money/providers/space_rental_providers.dart';
import 'booking_range_text.dart';
import 'booking_sheet.dart';
import 'rent_out_help.dart';

/// The business a place is in: its id, name, time zone and currency, and how it counts a length: its booking
/// granularity (by its wire name) and its working day.
typedef RentalBusiness = ({String id, String name, String timezone, String currency, String? granularity, WorkHours hours});

/// The "Rent out" button of a place's sheet; nothing where renting out is not offered.
class SpaceRentOutButton extends ConsumerWidget {
  const SpaceRentOutButton({
    super.key,
    required this.place,
    required this.title,
    required this.initial,
    required this.business,
    required this.offered,
  });

  /// The place rented out; null while the sheet does not know it.
  final RentalPlace? place;
  final String title;
  final ({DateTime start, DateTime end}) initial;
  final RentalBusiness business;

  /// Whether renting out is offered here: the rental and the billing customers on, to who manages billing.
  final bool offered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = place;
    if (!offered || target == null) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: const ValueKey('space-rent-out'),
        icon: const Icon(Icons.key_outlined),
        label: Text(context.l10n.spaceRentalRentOut),
        onPressed: () => unawaited(_start(context, ref, target)),
      ),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref, RentalPlace place) async {
    final choice = await showAppSheet<BookingChoice>(
      context: context,
      isScrollControlled: true,
      builder: (context) => BookingSheet(
        seatName: title,
        now: ref.read(clockProvider).now(),
        timezone: business.timezone,
        resourceContext: [business.name],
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
      business: business,
      place: place,
      title: title,
      startsAt: choice.start,
      endsAt: choice.end,
    ).open(context);
  }
}

/// The units a length is chosen in.
final _lengthUnits = [
  for (final u in PriceUnit.values)
    if (u.hasLength) u,
];

/// The rental of one place: the customer, the length, where it ends and what it is charged, Rent out.
class RentOutTask extends ConsumerStatefulWidget {
  const RentOutTask({
    super.key,
    required this.business,
    required this.place,
    required this.title,
    required this.startsAt,
    required this.endsAt,
  });

  final RentalBusiness business;
  final RentalPlace place;
  final String title;
  final DateTime startsAt;

  /// The end picked: the rental's end while no length is chosen.
  final DateTime endsAt;

  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<RentOutTask> createState() => _RentOutTaskState();
}

class _RentOutTaskState extends ConsumerState<RentOutTask> {
  /// One request for this rental: a retry after a lost answer is answered once.
  final _requestId = newRequestId();
  final _count = TextEditingController(text: '1');
  String? _customer;

  /// The unit a length is chosen in; null: the time as picked.
  PriceUnit? _unit;

  /// Whether the last answer was that the place's floor is rented and the place has no active lease.
  bool _leaseMissing = false;

  int? get _units => _unit == null ? null : int.tryParse(_count.text.trim());

  /// Where the rental ends: as picked, or after the length chosen, by the business's own clock and rules.
  DateTime? _end() {
    final unit = _unit;
    if (unit == null) return widget.endsAt;
    final n = _units;
    if (n == null) return null;
    final hours = widget.business.hours;
    final rules = PriceUnitRules(
      granularity: widget.business.granularity,
      halfBoundaryMinutes: hours.halfBoundaryMinutes,
      halfDayHours: hours.halfDayHours,
    );
    final location = tz.timeZoneDatabase.locations[widget.business.timezone] ?? tz.UTC;
    return priceUnitSpanEnd(unit.wire, widget.startsAt, n, location, rules);
  }

  Future<String?> _rent() async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final customer = _customer!;
    final outcome = await ref.read(spaceRentalsProvider).rent(widget.business.id, (
      requestId: _requestId,
      customerId: customer,
      place: widget.place,
      startsAt: widget.startsAt,
      endsAt: _unit == null ? widget.endsAt : null,
      unit: _unit,
      units: _units,
    ));
    final leaseMissing =
        outcome is CommandRefused<SpaceRented> &&
        rentedFloorRefusalOf(outcome.refusal)?.rule == RentedFloorRule.notLeased;
    if (mounted) setState(() => _leaseMissing = leaseMissing);
    switch (outcome) {
      case CommandDone():
        final name = (ref.read(billingCustomersProvider(widget.business.id)).value ?? const <BillingParty>[]) // empty-ok: words the snack only
            .where((c) => c.subjectId == customer)
            .map((c) => c.displayName)
            .firstOrNull;
        if (mounted) AppSnack.success(context, l10n.spaceRentalDone(name ?? ''));
        return null;
      case CommandRefused(:final refusal):
        return rentalRefusalText(l10n, refusal, place: widget.title, format: format);
      case CommandHeld() || CommandUnreached():
        return l10n.bookChartRefused;
    }
  }

  /// "€360.00: 3 × day · €120.00" (a price in all: "3 × day"), and whose prices they are when a parent's.
  String _chargedText(AppLocalizations l10n, MoneyFormat money, RentalQuote q) {
    final unit = priceUnitLabel(l10n, q.unit);
    final line = switch (q.mode) {
      PriceLineMode.perUnit => '${q.units} × $unit · ${money.formatMinor(q.unitPriceMinor)}',
      PriceLineMode.flat => '${q.units} × $unit',
    };
    final amount = money.formatMinor(q.amountMinor);
    return q.owner.id == widget.place.id
        ? l10n.spaceRentalCharged(amount, line)
        : l10n.spaceRentalChargedOf(amount, line);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(widget.business.currency);
    final customers = [
      for (final c in ref.watch(billingCustomersProvider(widget.business.id)).value ?? const <BillingParty>[]) // empty-ok: none sent
        if (!c.archived) c,
    ];
    final end = _end();
    return AppFormSheet(
      title: l10n.spaceRentalTaskTitle(widget.title),
      submitLabel: l10n.spaceRentalRentOut,
      submitKey: const ValueKey('space-rent-out-confirm'),
      validate: () => {
        if (_customer == null) 'customer': l10n.spaceRentalCustomerGone,
        if (_unit != null && end == null) 'count': l10n.spaceRentalBadPlace,
      },
      onDispose: _count.dispose,
      onSubmit: _rent,
      builder: (context, refresh) => [
        Text(
          bookingRangeText(context, format, l10n, widget.startsAt, end ?? widget.endsAt),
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
        Row(
          children: [
            Expanded(
              flex: 2,
              child: AppDropdownField<PriceUnit?>(
                key: const ValueKey('space-rent-out-unit'),
                label: l10n.spaceRentalLength,
                value: _unit,
                items: [
                  (null, l10n.spaceRentalLengthAsPicked),
                  for (final u in _lengthUnits) (u, priceUnitLabel(l10n, u)),
                ],
                onChanged: (u) => setState(() => _unit = u),
              ),
            ),
            if (_unit != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppTextField(
                  key: const ValueKey('space-rent-out-count'),
                  controller: _count,
                  fieldKey: 'count',
                  label: l10n.spaceRentalLengthCount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ],
        ),
        const FormGap(),
        // no count typed yet is no length to price: the count's own field says so when the rental is asked for
        if (end != null && end.isAfter(widget.startsAt))
          RentalPriceLine(
            ask: (
              workspaceId: widget.business.id,
              place: widget.place,
              from: widget.startsAt,
              to: end,
              unit: _unit,
            ),
            currency: widget.business.currency,
            charged: (quote) => _chargedText(l10n, money, quote),
          ),
        if (_leaseMissing) ...[
          const FormGap(),
          RentedFloorActions(workspaceId: widget.business.id),
        ],
      ],
    );
  }
}
