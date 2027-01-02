// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3308 — the pass part of a guest pass sale, shown inside THE identity
// form (PersonalInfoForm.extraSection) so one Save sends the guest and
// the pass together. The host keeps the draft; this only edits it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/time/business_calendar.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_calendar.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/guest_pass.dart';
import '../../domain/payment_method.dart';
import '../../providers/guest_pass_taken_seam.dart';
import '../../providers/money_workspace_seam.dart';
import '../payment_method_labels.dart';

/// #5237 -- the days a pass may cover in the space: its own calendar's today to
/// its booking horizon (open-ended while the policy is read).
/// [listen] false reads it outside a build (a save).
GuestPassWindow guestPassWindowOf(WidgetRef ref, {bool listen = true}) {
  final policies = listen
      ? ref.watch(bookingPoliciesProvider)
      : ref.read(bookingPoliciesProvider);
  return guestPassWindow(
    businessDayOf(ref.read(businessCalendarProvider), ref.read(clockProvider).now()),
    policies.value?.advanceHorizonDays,
  );
}

/// The sentence for a draft's first problem; [window] names the horizon.
String guestPassProblemText(
  BuildContext context,
  GuestPassProblem p,
  GuestPassWindow window,
) {
  final l10n = context.l10n;
  return switch (p) {
      GuestPassProblem.noOffer => l10n.guestPassProblemNoOffer,
      GuestPassProblem.offerUnavailable => l10n.guestPassProblemOfferUnavailable,
      GuestPassProblem.noSeat => l10n.guestPassProblemNoSeat,
      GuestPassProblem.seatUnavailable => l10n.guestPassProblemSeatUnavailable,
      GuestPassProblem.seatTaken => l10n.guestPassProblemSeatTaken,
      GuestPassProblem.beforeToday => l10n.guestPassProblemBeforeToday,
      GuestPassProblem.beyondHorizon => l10n.guestPassProblemHorizon(
        appFormatOf(context).calendarDay(window.last ?? window.first),
      ),
      GuestPassProblem.endBeforeStart => l10n.guestPassProblemEndBeforeStart,
      GuestPassProblem.daysOutOfRange => l10n.guestPassProblemDays,
      GuestPassProblem.hourlyOneDay => l10n.guestPassProblemHourlyOneDay,
    };
}

class GuestPassSaleSection extends ConsumerWidget {
  const GuestPassSaleSection({
    super.key,
    required this.draft,
    required this.offers,
    required this.places,
    required this.currency,
    required this.onChanged,
  });

  final GuestPassDraft draft;
  final List<GuestPassOffer> offers;
  final List<GuestPassPlace> places;
  final MoneyFormat currency;
  final ValueChanged<GuestPassDraft> onChanged;

  GuestPassDraft _with({
    GuestPassOffer? offer,
    String? seatId,
    DateTime? day,
    int? startMinutes,
    int? endMinutes,
    int? days,
    bool? paid,
    String? method,
  }) {
    final o = offer ?? draft.offer;
    return GuestPassDraft(
      offer: o,
      seatId: seatId ?? draft.seatId,
      day: day ?? draft.day,
      startMinutes: startMinutes ?? draft.startMinutes,
      endMinutes: endMinutes ?? draft.endMinutes,
      days: o?.unit == GuestPassUnit.hour ? 1 : (days ?? draft.days),
      paid: paid ?? draft.paid,
      method: method ?? draft.method,
    );
  }

  Future<void> _pickTime(BuildContext context, {required bool start}) async {
    final minutes = start ? draft.startMinutes : draft.endMinutes;
    final picked = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null) return;
    final m = picked.hour * 60 + picked.minute;
    onChanged(start ? _with(startMinutes: m) : _with(endMinutes: m));
  }

  /// #5237 -- the first day is picked inside the space's window, whatever
  /// the draft holds: picking again never widens it. A draft outside it
  /// (the clock or the policy moved) opens on the nearest day it allows.
  Future<void> _pickDay(
    BuildContext context,
    GuestPassWindow window,
    DateTime horizon,
  ) async {
    final lastStart = DateTime(
      horizon.year,
      horizon.month,
      horizon.day - (draft.days - 1),
    );
    final last = lastStart.isBefore(window.first) ? window.first : lastStart;
    final day = DateTime(draft.day.year, draft.day.month, draft.day.day);
    final picked = await showAppDatePicker(
      context: context,
      initialDate: day.isBefore(window.first)
          ? window.first
          : (day.isAfter(last) ? last : day),
      firstDate: window.first,
      lastDate: last,
    );
    if (picked != null) onChanged(_with(day: picked));
  }

  String _clock(AppFormat format, int minutes) =>
      format.wallTime(DateTime(2000, 1, 1, 0, minutes));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final window = guestPassWindowOf(ref);
    final taken = switch (draft.time) {
      // while it is not known what is taken, nothing is marked: the server holds the sale to it
      final time? => ref.watch(guestPassTakenSeatsProvider(time)).settled ?? const <String>{},
      null => const <String>{},
    };
    final problems = guestPassProblems(
      draft,
      window: window,
      offers: offers,
      places: places,
      taken: taken,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._choices(l10n, taken),
        const FormGap(),
        ..._when(context, format, window),
        if (draft.offer?.unit != GuestPassUnit.hour) _daysRow(l10n),
        ..._payment(l10n),
        const FormGap(),
        Text(
          _summary(l10n, format, ref.watch(businessCalendarProvider)),
          key: const ValueKey('guest-pass-summary'),
        ),
        ..._charge(context, l10n),
        if (problems.isNotEmpty)
          Text(
            guestPassProblemText(context, problems.first, window),
            key: const ValueKey('guest-pass-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  /// The pass and the place. #5237 -- a choice a refresh took away stays
  /// shown, said unavailable, until the person picks another: it is never
  /// swapped silently. A [taken] place is shown as such and cannot be chosen.
  List<Widget> _choices(AppLocalizations l10n, Set<String> taken) {
    final offer = draft.offer;
    final onSale = offers.where((o) => o.active).toList();
    final goneOffer =
        offer != null && !onSale.any((o) => o.id == offer.id) ? offer : null;
    final seat = draft.seatId;
    final goneSeat =
        seat != null && !places.any((p) => p.seatId == seat) ? seat : null;
    return [
      AppDropdownField<String>(
        key: const ValueKey('guest-pass-offer'),
        label: l10n.guestPassChoose,
        value: offer?.id,
        items: [
          if (goneOffer != null)
            (goneOffer.id, l10n.guestPassUnavailable(goneOffer.name)),
          for (final o in onSale) (o.id, '${o.name} · ${_price(l10n, o)}'),
        ],
        isEnabled: (id) => id != goneOffer?.id,
        onChanged: (id) =>
            onChanged(_with(offer: onSale.firstWhere((o) => o.id == id))),
      ),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('guest-pass-seat'),
        label: l10n.guestPassSeat,
        value: draft.seatId,
        items: [
          if (goneSeat != null)
            (goneSeat, l10n.guestPassUnavailable(l10n.guestPassSeat)),
          for (final p in places) (p.seatId, taken.contains(p.seatId) ? l10n.guestPassSeatTaken(p.label) : p.label),
        ],
        isEnabled: (id) => id != goneSeat && !taken.contains(id),
        onChanged: (id) => onChanged(_with(seatId: id)),
      ),
    ];
  }

  /// The first day and the daily window, in the person's time format.
  List<Widget> _when(
    BuildContext context,
    AppFormat format,
    GuestPassWindow window,
  ) => [
    ListTile(
      key: const ValueKey('guest-pass-day'),
      contentPadding: EdgeInsets.zero,
      title: Text(context.l10n.bookPeriodsFrom),
      subtitle: Text(format.calendarDay(draft.day)),
      trailing: const Icon(Icons.calendar_today_outlined),
      // the first day is picked once the space's horizon is read
      onTap: switch (window.last) {
        final horizon? => () => _pickDay(context, window, horizon),
        null => null,
      },
    ),
    Row(
      children: [
        Expanded(
          child: ListTile(
            key: const ValueKey('guest-pass-from'),
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.guestPassFrom),
            subtitle: Text(_clock(format, draft.startMinutes)),
            onTap: () => _pickTime(context, start: true),
          ),
        ),
        Expanded(
          child: ListTile(
            key: const ValueKey('guest-pass-to'),
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.guestPassTo),
            subtitle: Text(_clock(format, draft.endMinutes)),
            onTap: () => _pickTime(context, start: false),
          ),
        ),
      ],
    ),
  ];

  Widget _daysRow(AppLocalizations l10n) => Row(
    children: [
      Expanded(child: Text(l10n.guestPassDays)),
      IconButton(
        key: const ValueKey('guest-pass-days-less'),
        tooltip: l10n.guestPassDaysLess,
        icon: const Icon(Icons.remove_circle_outline),
        onPressed: draft.days > 1
            ? () => onChanged(_with(days: draft.days - 1))
            : null,
      ),
      Text('${draft.days}', key: const ValueKey('guest-pass-days')),
      IconButton(
        key: const ValueKey('guest-pass-days-more'),
        tooltip: l10n.guestPassDaysMore,
        icon: const Icon(Icons.add_circle_outline),
        onPressed: draft.days < guestPassMaxDays
            ? () => onChanged(_with(days: draft.days + 1))
            : null,
      ),
    ],
  );

  /// Whether the money was taken, and how.
  List<Widget> _payment(AppLocalizations l10n) => [
    SwitchListTile(
      key: const ValueKey('guest-pass-paid'),
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.guestPassPaid),
      value: draft.paid,
      onChanged: (v) => onChanged(_with(paid: v)),
    ),
    if (draft.paid)
      AppDropdownField<PaymentMethod>(
        key: const ValueKey('guest-pass-method'),
        label: l10n.guestPassMethod,
        value: PaymentMethod.values
            .where((m) => m.wireName == draft.method)
            .firstOrNull,
        items: [
          for (final m in PaymentMethod.displayOrder)
            (m, paymentMethodLabel(l10n, m)),
        ],
        onChanged: (m) => onChanged(_with(method: m?.wireName ?? '')),
      ),
  ];

  /// The charge, and whether a payment is recorded with it.
  List<Widget> _charge(BuildContext context, AppLocalizations l10n) {
    final offer = draft.offer;
    return [
      if (offer != null)
        Text(
          l10n.guestPassTotal(
            '${guestPassUnits(draft)}',
            currency.formatMinor(offer.priceCents),
            currency.formatMinor(guestPassAmountCents(draft)),
          ),
          key: const ValueKey('guest-pass-total'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      Text(
        draft.paid ? l10n.guestPassPaymentRecorded : l10n.guestPassPaymentOpen,
        key: const ValueKey('guest-pass-payment'),
      ),
    ];
  }

  /// The days, the daily window and the clock they are read on (UTC until
  /// the space's calendar is read, as every business date).
  String _summary(
    AppLocalizations l10n,
    AppFormat format,
    WorkspaceCalendar? calendar,
  ) => l10n.guestPassSummary(
    draft.offer?.unit == GuestPassUnit.hour ? 1 : draft.days,
    format.calendarDay(draft.day),
    format.calendarDay(draft.lastDay),
    _clock(format, draft.startMinutes),
    _clock(format, draft.endMinutes),
    calendar?.location.name ?? 'UTC',
  );

  String _price(AppLocalizations l10n, GuestPassOffer o) {
    final p = currency.formatMinor(o.priceCents);
    return o.unit == GuestPassUnit.hour
        ? l10n.guestPassPerHour(p)
        : l10n.guestPassPerDay(p);
  }
}
