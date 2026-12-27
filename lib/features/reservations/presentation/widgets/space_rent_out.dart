// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Renting a place out to a customer is one form, opened from a place's own sheet or from the page of renting out: the
// customer, the place or the whole site, the day, until when or for how long, and the price with its VAT above the button
// that rents it out. The server books the place for the customer and charges the price; a refusal is said in words and keeps
// what was chosen. Offered to who manages billing, with the rental on: a customer or a member rents,
// with the one record the business has of them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/codes/dk_code.dart';
import '../../../../core/codes/pg_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/time/workspace_calendar.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/price_units.dart';
import '../../../money/domain/rental_price.dart';
import '../../../money/domain/rented_floor_refusal_from_json.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/presentation/rental/rental_words.dart';
import '../../../money/presentation/standalone/document_buyer.dart' show documentCustomerShownName;
import '../../../money/presentation/standalone/document_customer_field.dart';
import '../../../money/providers/customer_rentals_providers.dart';
import '../../../money/providers/rental_charge_providers.dart' show rentalsToInvoiceProvider;
import '../../../money/providers/space_rental_providers.dart';
import '../../domain/rent_out_places.dart';
import '../../domain/rent_out_time.dart';
import 'booking_range_text.dart';
import 'rent_out_help.dart';
import 'rent_out_place_field.dart';
import 'rent_out_repeat_fields.dart';
import 'rent_out_time_fields.dart';

/// The business a place is in: its id, name, time zone and currency, and how it counts a length: its booking
/// granularity (by its wire name) and its working day.
typedef RentalBusiness = ({String id, String name, String timezone, String currency, String? granularity, WorkHours hours});

/// The "Rent out" button of a place's sheet; nothing where renting out is not offered.
class SpaceRentOutButton extends StatelessWidget {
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

  /// The time the form starts with.
  final ({DateTime start, DateTime end}) initial;
  final RentalBusiness business;

  /// Whether renting out is offered here: the rental on, to who manages billing.
  final bool offered;

  @override
  Widget build(BuildContext context) {
    final target = place;
    if (!offered || target == null) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: const ValueKey('space-rent-out'),
        icon: const Icon(Icons.key_outlined),
        label: Text(context.l10n.spaceRentalRentOut),
        onPressed: () => unawaited(
          RentOutTask(
            business: business,
            place: target,
            title: title,
            startsAt: initial.start,
            endsAt: initial.end,
          ).open(context),
        ),
      ),
    );
  }
}

/// The one form that rents out a place, or a whole site, to a customer.
class RentOutTask extends ConsumerStatefulWidget {
  const RentOutTask({
    super.key,
    required this.business,
    this.place,
    this.site,
    this.title,
    this.startsAt,
    this.endsAt,
    this.onInvoice,
  });

  final RentalBusiness business;

  /// The place it opens with, by its name [title]; null: it is chosen in the form.
  final RentalPlace? place;
  final String? title;

  /// The whole site it opens with, by its name [title]; null: a place, or none yet.
  final RentalSite? site;

  /// The time it opens with; null: the next full hour.
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Told the address of the invoice when the place was rented out to be invoiced at once; null: only renting is offered.
  final ValueChanged<String>? onInvoice;

  /// Opens the form: a sheet on a phone, a dialog on a tablet, beside the page at the desk. True once a place was rented.
  /// The invoice asked for with it opens once the form is closed.
  Future<bool> open(BuildContext context) async {
    String? invoice;
    final form = RentOutTask(
      business: business,
      place: place,
      site: site,
      title: title,
      startsAt: startsAt,
      endsAt: endsAt,
      onInvoice: (address) => invoice = address,
    );
    final rented = await showTask<bool>(context, size: TaskSize.standard, builder: (_) => form) ?? false;
    if (invoice case final address? when rented && context.mounted) {
      final router = GoRouter.of(context);
      // the sheet of a place stands over the pages: it makes way for the invoice
      if (ModalRoute.of(context) is PopupRoute) Navigator.of(context).pop();
      unawaited(router.push<void>(address));
    }
    return rented;
  }

  @override
  ConsumerState<RentOutTask> createState() => _RentOutTaskState();
}

class _RentOutTaskState extends ConsumerState<RentOutTask> {
  static const _customerKey = 'customer';
  static const _placeKey = 'place';

  /// One request for this rental: a retry after a lost answer is answered once.
  final _requestId = newRequestId();

  /// Whether an answer to it did not come.
  final _sent = SentRequests();
  final _count = TextEditingController(text: '1');
  /// The business's own clock; the universal one where its zone is not known, never the device's.
  late final tz.Location _location = _today == null ? tz.UTC : workspaceLocationOf(widget.business.timezone);
  late final RentOutTime _time = switch ((widget.startsAt, widget.endsAt)) {
    (final start?, final end?) => RentOutTime.of(start, end, _location),
    _ => RentOutTime.nextHour(ref.read(clockProvider).now(), _location),
  };
  late RentOutTarget? _target = widget.place == null && widget.site == null
      ? null
      : (name: widget.title ?? '', place: widget.place, site: widget.site);
  final _repeat = RentOutRepeat();

  /// The subject id of whoever rents; null while nobody is chosen.
  String? _customerId;

  /// The name whoever rents is shown under, for the notice once it is rented.
  String _customerName = '';

  /// The rule of the rented floor that refused the last answer, or null when none did.
  RentedFloorRule? _floorRefused;

  /// The reservations made that an invoice made right away bills; of a repeat those of its first month.
  List<String> _toInvoice = const [];

  PriceUnitRules get _rules => PriceUnitRules(
    granularity: widget.business.granularity,
    halfBoundaryMinutes: widget.business.hours.halfBoundaryMinutes,
    halfDayHours: widget.business.hours.halfDayHours,
  );

  /// The business's day now, the first a place is rented out for; null when its calendar is not known.
  DateTime? get _today => businessTodayAt(ref.read(clockProvider).now(), widget.business.timezone).date;

  /// The time chosen, or null while it is none that can be rented.
  ({DateTime from, DateTime to})? get _span {
    if (_time.problem(_location, _rules, today: _today) != null) return null;
    return (from: _time.start(_location)!, to: _time.end(_location, _rules)!);
  }

  /// What the price is asked for; null while the place or the time is missing. A whole site is booked by its start and its
  /// end alone, so its floors are priced without the unit.
  RentalPriceAsk? get _ask => switch ((_target, _span)) {
    (final target?, (:final from, :final to)) => RentalPriceAsk(
      workspaceId: widget.business.id,
      timezone: widget.business.timezone,
      places: switch (target.site) {
        final site? => [for (final id in site.floors.keys) (kind: RentalPlaceKind.level, id: id)],
        null => [target.place!],
      },
      from: from,
      to: to,
      unit: target.site == null ? _time.unit : null,
    ),
    _ => null,
  };

  /// The repeat asked for; null when the place is rented once, for a whole site, which is booked once, and while the place,
  /// the time or the last day is missing.
  RentalSeriesAsk? get _series => switch ((_target?.place, _repeat.every, _repeat.until, _span)) {
    (final place?, final every?, final until?, (:final from, :final to)) => (
      workspaceId: widget.business.id,
      place: place,
      startsAt: from,
      endsAt: _time.unit == null ? to : null,
      unit: _time.unit,
      units: _time.unit == null ? null : _time.units,
      repeat: every,
      until: until,
    ),
    _ => null,
  };

  bool get _repeats => _repeat.every != null && _target?.site == null;

  /// What is wrong with the last day of a repeat, or null.
  String? _repeatProblem(AppLocalizations l10n) {
    if (!_repeats) return null;
    if (_repeat.until == null) return l10n.dateFieldRequired;
    final series = _series;
    final problem = series == null ? null : rentalSeriesWindows(series, _location, _rules).problem;
    return problem == null ? null : rentalSeriesProblemText(l10n, problem);
  }

  FieldErrors _problems() {
    final l10n = context.l10n;
    return {
      if (_customerId == null) _customerKey: l10n.quoteChooseCustomer,
      if (_target == null) _placeKey: l10n.spaceRentalChoosePlace,
      ...RentOutTimeKeys.errorsOf(l10n, _time.problem(_location, _rules, today: _today)),
      rentOutUntilDayKey: ?_repeatProblem(l10n),
    };
  }

  /// Says that the place was rented and keeps [reservations] for an invoice made right away.
  void _rented(String notice, List<String> reservations) {
    AppSnack.success(context, notice);
    ref.invalidate(rentalsToInvoiceProvider(widget.business.id));
    _toInvoice = reservations;
  }

  /// Rents as [_rent] does, and names the invoice of what was rented; null once done, else why not.
  Future<String?> _rentAndInvoice() async {
    final refused = await _rent();
    if (refused == null && _toInvoice.isNotEmpty) {
      widget.onInvoice?.call(Routes.invoicingRentalsOf(_customerId!, reservationIds: _toInvoice));
    }
    return refused;
  }

  /// Rents the place or the site; null once done, else why not.
  Future<String?> _rent() async {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final (target, customerId, customerName) = (_target!, _customerId!, _customerName);
    if (_series case final series?) {
      return _rentSeries(series, (id: customerId, name: customerName), target.name);
    }
    final CommandOutcome<Object?> outcome;
    if (target.site case final site?) {
      final ask = _ask!;
      final price = await ref.read(rentalPriceProvider(ask).future);
      if (price.unpriced.firstOrNull case final floor?) return l10n.spaceRentalFloorNoPrice(site.floors[floor.id] ?? '');
      outcome = _sent.read(_requestId, await _rentSite(ask, site, customerId, price));
      // the server compares the amounts shown with its own: one that differs changed since they were read
      if (mounted && outcome is CommandRefused<Object?> && outcome.refusal.code == DkCode.dkk38) {
        readRentalPriceAgain(ref, ask);
        return l10n.spaceRentalPriceChanged;
      }
    } else {
      final answer = await ref.read(spaceRentalsProvider).rent(widget.business.id, (
        requestId: _requestId,
        customerId: customerId,
        place: target.place!,
        startsAt: _time.start(_location)!,
        endsAt: _time.unit == null ? _time.end(_location, _rules) : null,
        unit: _time.unit,
        units: _time.unit == null ? null : _time.units,
      ));
      outcome = _sent.read(_requestId, answer);
    }
    if (!mounted) return null;
    switch (outcome) {
      case CommandDone(:final value):
        _rented(l10n.spaceRentalDone(customerName), switch (value) {
          final SpaceRented place => [place.reservationId],
          final List<String> floors => floors,
          _ => const [],
        });
        return null;
      case CommandRefused(:final refusal):
        setState(() => _floorRefused = rentedFloorRefusalOf(refusal)?.rule);
        return rentalRefusalText(l10n, refusal, place: target.name, format: format);
      case CommandHeld():
        return l10n.bookChartRefused;
      case CommandUnreached(:final failure):
        return serverAnswerText(l10n, failure) ?? l10n.bookChartRefused;
    }
  }

  /// Rents the place on every free date of [series]; null once done, else why not. The notice names the dates left out, also
  /// one that was taken after the form listed them.
  Future<String?> _rentSeries(RentalSeriesAsk series, ({String id, String name}) customer, String place) async {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final answer = await ref
        .read(spaceRentalsProvider)
        .rentSeries(series, requestId: _requestId, customerId: customer.id);
    final outcome = _sent.read(_requestId, answer);
    if (!mounted) return null;
    switch (outcome) {
      case CommandDone(:final value):
        final done = l10n.spaceRentalSeriesDone(value.booked, customer.name);
        final notice = [
          done,
          if (value.taken.isNotEmpty) l10n.spaceRentalSeriesLeftOut(rentalDaysText(format, value.taken)),
        ].join(' ');
        _rented(notice, reservationsOfFirstMonth(value.reservations, _location));
        return null;
      case CommandRefused(:final refusal):
        // what was listed may have changed since
        ref.invalidate(rentalSeriesDatesProvider(series));
        setState(() => _floorRefused = rentedFloorRefusalOf(refusal)?.rule);
        final why = switch (refusal.code) {
          PgCode.exclusionViolation => l10n.spaceRentalAllTaken,
          DkCode.dkk34 => rentalSeriesProblemText(l10n, RentalSeriesProblem.tooMany),
          _ => rentalRefusalText(l10n, refusal, place: place, format: format),
        };
        final day = rentalSeriesRefusedDay(refusal.details);
        return day == null ? why : l10n.spaceRentalSeriesRefused(rentalDaysText(format, [day]), why);
      case CommandHeld():
        return l10n.bookChartRefused;
      case CommandUnreached(:final failure):
        return serverAnswerText(l10n, failure) ?? l10n.bookChartRefused;
    }
  }

  /// Rents every floor of [site] in one booking, at the amounts [price] shows.
  Future<CommandOutcome<List<String>>> _rentSite(
    RentalPriceAsk ask,
    RentalSite site,
    String customerId,
    RentalPrice price,
  ) => ref.read(spaceRentalsProvider).rentSite((
    workspaceId: ask.workspaceId,
    requestId: _requestId,
    customerId: customerId,
    siteId: site.id,
    from: ask.from,
    to: ask.to,
    prices: {for (final q in price.quotes) q.place.id: q.quote!.amountMinor},
  ));

  /// The price above the buttons, or what is still missing for one; after a rented floor's refusal, the ways on.
  Widget _priceBar(AppLocalizations l10n) {
    final ask = _ask;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ask == null || (_repeats && (_series == null || _repeatProblem(l10n) != null)))
          Text(
            ask == null ? l10n.spaceRentalPriceWaits : l10n.spaceRentalDatesWait,
            key: const ValueKey('space-rent-out-price-waits'),
          )
        else if (_series case final series?)
          RentalSeriesPriceLine(ask: series, currency: widget.business.currency)
        else
          RentalPriceLine(ask: ask, currency: widget.business.currency, floors: _target?.site?.floors),
        if (_floorRefused case final rule?) RentedFloorActions(workspaceId: widget.business.id, rule: rule),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_customerId case final id?) _customerName = documentCustomerShownName(ref, widget.business.id, id);
    return AppFormSheet(
      title: switch (_target?.name) {
        final name? when name.isNotEmpty => l10n.spaceRentalTaskTitle(name),
        _ => l10n.spaceRentalRentOut,
      },
      submitLabel: l10n.spaceRentalRentOut,
      submitKey: const ValueKey('space-rent-out-confirm'),
      validate: _problems,
      onDispose: _count.dispose,
      onSubmit: _rent,
      alternatives: [
        if (widget.onInvoice != null && ref.watch(mayInvoiceRentalsProvider))
          (
            label: l10n.rentOutAndInvoice,
            key: const ValueKey('space-rent-out-invoice'),
            onSubmit: _rentAndInvoice,
          ),
      ],
      pinned: (context) => _priceBar(l10n),
      builder: (context, refresh) {
        // the title and what was refused belong to this form: both are drawn again with the fields
        void changed(VoidCallback change) {
          setState(() {
            change();
            _floorRefused = null;
          });
          refresh();
        }

        return [
          DocumentCustomerField(
            keyPrefix: 'space-rent-out',
            workspaceId: widget.business.id,
            value: _customerId,
            hint: l10n.quoteChooseCustomer,
            fieldKey: _customerKey,
            onChanged: (id) => changed(() => _customerId = id),
            onRecordChanged: () => changed(() {}),
          ),
          RentOutPlaceField(
            workspaceId: widget.business.id,
            value: _target,
            fieldKey: _placeKey,
            onChanged: (target) => changed(() => _target = target),
          ),
          RentOutTimeFields(
            time: _time,
            count: _count,
            today: _today,
            // recorder-key-exempt: each of its fields carries its own key
            onChanged: () => changed(() {}),
          ),
          if (_target?.site == null)
            RentOutRepeatFields(
              repeat: _repeat,
              first: _time.day,
              // recorder-key-exempt: each of its fields carries its own key
              onChanged: () => changed(() {}),
            ),
          if (_span case (:final from, :final to))
            Text(
              bookingDayAndRangeText(
                context,
                businessClockFormatOf(context),
                l10n,
                day: businessClockFormatOf(context).shortDate(from),
                start: from,
                end: to,
              ),
              key: const ValueKey('space-rent-out-period'),
            ),
          if ((_ask, _target?.site) case (final ask?, final site?))
            RentalFloorPrices(ask: ask, currency: widget.business.currency, floors: site.floors),
        ];
      },
    );
  }
}
