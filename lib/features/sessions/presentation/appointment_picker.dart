// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The appointment picker: a service, a practitioner or anyone, a day and one of the free times the server computes, then
// Book. The server decides every free time; a time taken meanwhile is refused with the next free times, offered here at
// once. An answer that never came is sent again with the same request (it is never booked twice). Times are the
// business's, on its clock. The booking page holds it on a phone; at the desk it stands in the panel beside the
// appointments' grid, opened on the practitioner, the day and the time tapped there ([AppointmentDeskStart]).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/providers/activity_words_provider.dart';
import '../../money/providers/business_day_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show myMemberProvider, readyWorkspaceContextProvider;
import '../application/session_booking_commands.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart' show SessionBookingAnswer;
import '../providers/session_booking_providers.dart';
import '../providers/session_desk_customer_providers.dart' show deskCustomersProvider;
import '../providers/session_roster_providers.dart' show rosterDayProvider;
import 'appointment_moving_line.dart';
import 'session_client_picker.dart';

/// Where the desk opens the picker: the practitioner and the day of the free time tapped on the grid, and the instant
/// tapped (null: none, the first time is not picked). [onBooked] replaces going back once the appointment is booked:
/// the panel closes, the page stays.
@immutable
class AppointmentDeskStart {
  const AppointmentDeskStart({required this.day, required this.onBooked, this.practitionerId, this.at});

  final String? practitionerId;
  final DateTime day;
  final DateTime? at;

  /// Told when the appointment booked starts.
  final ValueChanged<DateTime> onBooked;
}

/// Picks and books an appointment: for oneself (the signed-in member), for a client ([forClient]), or one's own moved
/// ([moving]). The booking page and the desk's panel ([desk]) hold it.
class AppointmentPicker extends ConsumerStatefulWidget {
  const AppointmentPicker({
    required this.workspaceId,
    required this.services,
    this.moving,
    this.forClient = false,
    this.desk,
    super.key,
  });

  final String workspaceId;
  final List<AppointmentService> services;
  final String? moving;
  final bool forClient;

  /// Opened from the desk's grid; null on the booking page.
  final AppointmentDeskStart? desk;

  @override
  ConsumerState<AppointmentPicker> createState() => _PickerState();
}

/// How many days ahead the picker offers (the server still decides which hold free times).
const _daysOffered = 14;

/// How many open days are asked at most, one after the other, to find the first with a free time.
const _daysAsked = 7;

class _PickerState extends ConsumerState<AppointmentPicker> {
  /// At the desk, the first service the practitioner tapped gives; otherwise the first one.
  late AppointmentService _service =
      widget.services.where((s) => _gives(s, widget.desk?.practitionerId)).firstOrNull ?? widget.services.first;

  /// null: anyone. For a client, a practitioner is always named: the one tapped at the desk when they give the service,
  /// else the first one offered, until another is picked.
  late String? _practitionerId = _firstFor(_service);

  /// The client booked for; null when booking for oneself.
  late final ClientPickerController? _client = widget.forClient ? ClientPickerController() : null;

  /// The instant tapped on the desk's grid: the first free time from it is offered as picked, until any other pick.
  late DateTime? _suggestAt = widget.desk?.at;

  /// Whether [practitionerId] gives service [s].
  static bool _gives(AppointmentService s, String? practitionerId) =>
      practitionerId != null && s.practitioners.any((p) => p.id == practitionerId);

  /// The practitioner a service starts on: none when booking for oneself (anyone), unless one person alone gives it.
  String? _firstFor(AppointmentService s) => !widget.forClient
      ? (s.practitioners.length == 1 ? s.practitioners.single.id : null)
      : _gives(s, widget.desk?.practitionerId)
      ? widget.desk?.practitionerId
      : s.practitioners.firstOrNull?.id;

  /// The day picked; at the desk, the day tapped.
  late DateTime? _day = widget.desk?.day;
  FreeTime? _time;

  /// The chip of the day shown, which may stand beyond the edge: it is brought into view whenever that day changes.
  final _dayChip = GlobalKey();
  DateTime? _dayInView;

  /// The next free times a refusal named, offered until another pick.
  List<FreeTime> _next = const [];
  bool _sending = false;

  @override
  void dispose() {
    _client?.dispose();
    super.dispose();
  }

  /// One change of the picker: what it changes, the time picked with it (none: the times are read again) and the next
  /// free times a refusal named (gone with any pick).
  void _pick(void Function() change, {FreeTime? time, List<FreeTime> next = const [], bool sending = false}) =>
      setState(() {
        change();
        _suggestAt = null;
        _time = time;
        _next = next;
        _sending = sending;
      });

  /// The day shown until one is picked: the first from [today] on which the business opens and a time is free. The days
  /// are read one after the other, the next only once the one before has answered that nothing is free, and each answer is
  /// the one the page then shows.
  DateTime _firstFreeDay(DateTime today) {
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    final open = [
      for (var i = 0; i < _daysOffered; i++)
        if (DateTime(today.year, today.month, today.day + i) case final day
            when calendar == null || calendar.openWeekdays.contains(day.weekday) && !calendar.isClosedOn(day))
          day,
    ].take(_daysAsked).toList();
    for (final day in open) {
      // a day still being read, or that could not be, is the one shown
      if (ref.watch(freeTimesProvider(_keyOf(day))).value?.isNotEmpty ?? true) return day;
    }
    return open.firstOrNull ?? today;
  }

  /// Brings the chip of [day] into view, without moving the page.
  void _showDay(DateTime day) {
    if (_dayInView == day) return;
    _dayInView = day;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _dayChip.currentContext;
      if (chip == null || !chip.mounted) return;
      unawaited(Scrollable.of(chip).position.ensureVisible(chip.findRenderObject()!, alignment: 0.5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    // the first day offered: today on the business's calendar
    final first = ref.watch(businessDayProvider);
    final day = _day ?? _firstFreeDay(first);
    _showDay(day);
    final time = _time ?? _suggested(day);
    return ListView(
      padding: AppSpacing.gutterAll,
      children: [
        if (_client case final client?) ...[
          SessionClientPicker(workspaceId: widget.workspaceId, controller: client),
          const FormGap(),
        ],
        if ((widget.moving, ref.watch(myMemberProvider).value?.id) case (final moving?, final memberId?)) ...[
          AppointmentMovingLine(
            workspaceId: widget.workspaceId,
            memberId: memberId,
            bookingId: moving,
            service: _service,
          ),
          const FormGap(),
        ],
        Text(l10n.appointmentService, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final s in widget.services)
              ChoiceChip(
                key: ValueKey('appointment-service-${s.id}'),
                label: Text(s.name),
                selected: s.id == _service.id,
                onSelected: (_) => _pick(() {
                  _service = s;
                  _practitionerId = _firstFor(s);
                }),
              ),
          ],
        ),
        const FormGap(),
        Text(
          switch (ref.watch(serviceActivityWordsProvider(widget.workspaceId)).of(_service.id)) {
            final activity? => lexiconText(
              context,
              key: 'sessionTimetablePractitioner',
              fallback: l10n.sessionTimetablePractitioner,
              activity: activity,
            ),
            null => l10n.appointmentPractitioner,
          },
          key: const ValueKey('appointment-practitioner-title'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            // for a client, a practitioner is always named; one person alone leaves nothing to choose
            if (!widget.forClient && _service.practitioners.length != 1)
              ChoiceChip(
                key: const ValueKey('appointment-anyone'),
                label: Text(l10n.appointmentAnyone),
                selected: _practitionerId == null,
                onSelected: (_) => _pick(() => _practitionerId = null),
              ),
            for (final p in _service.practitioners)
              ChoiceChip(
                key: ValueKey('appointment-practitioner-${p.id}'),
                label: Text(p.name),
                selected: _practitionerId == p.id,
                onSelected: (_) => _pick(() => _practitionerId = p.id),
              ),
          ],
        ),
        const FormGap(),
        Text(l10n.appointmentDay, style: Theme.of(context).textTheme.titleSmall),
        EdgeFadeScroll(
          child: Row(
            children: [
              for (var i = 0; i < _daysOffered; i++)
                if (DateTime(first.year, first.month, first.day + i) case final d)
                  Padding(
                    key: DateUtils.isSameDay(d, day) ? _dayChip : null,
                    padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                    child: ChoiceChip(
                      key: ValueKey('appointment-day-$i'),
                      label: Text(format.dates(DateShape.weekdayMonthDay).format(d)),
                      selected: DateUtils.isSameDay(d, day),
                      onSelected: (_) => _pick(() => _day = d),
                    ),
                  ),
            ],
          ),
        ),
        const FormGap(),
        Text(l10n.appointmentTime, style: Theme.of(context).textTheme.titleSmall),
        _times(context, day, time),
        if (_next.isNotEmpty) ...[
          const FormGap(),
          Text(l10n.appointmentNextTimes, style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final t in _next)
                ActionChip(
                  key: ValueKey('appointment-next-${t.startsAt.millisecondsSinceEpoch}'),
                  label: Text(format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
                  onPressed: () => _pick(() => _day = DateUtils.dateOnly(format.wall(t.startsAt)), time: t),
                ),
            ],
          ),
        ],
        const FormGap.large(),
        FilledButton(
          key: const ValueKey('appointment-confirm'),
          onPressed: time == null || _sending ? null : () => _book(context, time),
          child: Text(switch (time) {
            final t? when widget.moving != null =>
              l10n.appointmentMoveTo(format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
            final t? => l10n.appointmentConfirmAt(_service.name, format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
            null => l10n.appointmentConfirm,
          }),
        ),
      ],
    );
  }

  /// What the free times of [day] are read by: the service and the practitioner picked.
  FreeTimesKey _keyOf(DateTime day) =>
      (workspaceId: widget.workspaceId, serviceId: _service.id, practitionerId: _practitionerId, day: day);

  /// The first free time of [day] from the instant tapped at the desk, with the practitioner tapped; null once anything
  /// else is picked, before the times are read, or when none is left that day.
  FreeTime? _suggested(DateTime day) {
    final at = _suggestAt;
    if (at == null) return null;
    final times = ref.watch(freeTimesProvider(_keyOf(day))).value ?? const <FreeTime>[]; // empty-ok: none until read
    return times.where((t) => !t.startsAt.isBefore(at) && t.practitionerId == _practitionerId).firstOrNull;
  }

  /// The free times of [day] to pick from; [picked] is shown chosen.
  Widget _times(BuildContext context, DateTime day, FreeTime? picked) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final key = _keyOf(day);
    return AsyncReadBody.part(
      value: ref.watch(freeTimesProvider(key)),
      onRetry: () => ref.invalidate(freeTimesProvider(key)),
      data: (times) => times.isEmpty
          ? Text(_service.practitioners.length == 1 ? l10n.appointmentNoTimesOnePerson : l10n.appointmentNoTimes, key: const ValueKey('appointment-no-times'))
          : Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final t in times)
                  ChoiceChip(
                    key: ValueKey('appointment-time-${format.time(t.startsAt)}'),
                    label: Text(format.time(t.startsAt)),
                    selected: picked == t,
                    onSelected: (_) => _pick(() => _day = day, time: t),
                  ),
              ],
            ),
    );
  }

  /// Booked; or, where the service asks a deposit, held until [SessionBookingAnswer.heldUntil] while its invoice is paid
  /// from the person's finances.
  void _toldBooked(BuildContext context, SessionBookingAnswer answer) {
    final l10n = context.l10n;
    final deposit = answer.deposit;
    final until = answer.heldUntil;
    if (deposit == null || until == null) {
      AppSnack.success(context, l10n.appointmentBooked);
      return;
    }
    final format = businessClockFormatOf(context);
    final router = GoRouter.of(context);
    AppSnack.success(
      context,
      l10n.appointmentHeldForDeposit(
        format.moneyIn(deposit.currency).formatMinor(deposit.amountMinor),
        format.time(until),
        deposit.number,
      ),
      action: SnackBarAction(
        key: const ValueKey('appointment-pay-deposit'),
        label: l10n.appointmentPayDeposit,
        onPressed: () => router.push('${Routes.accountActivity}?workspace=${widget.workspaceId}'),
      ),
    );
  }

  /// Booked for [client]: what pays is said with it -- the deposit due and until when the time is held, where the
  /// service asks one; the client pays it, so no way to the staff member's own finances is offered.
  void _toldBookedFor(BuildContext context, String client, SessionBookingAnswer answer) {
    final l10n = context.l10n;
    final deposit = answer.deposit;
    final until = answer.heldUntil;
    if (deposit == null || until == null) {
      AppSnack.success(context, l10n.appointmentForClientBooked(client));
      return;
    }
    final format = businessClockFormatOf(context);
    AppSnack.success(
      context,
      l10n.appointmentForClientHeld(
        client,
        format.moneyIn(deposit.currency).formatMinor(deposit.amountMinor),
        format.time(until),
        deposit.number,
      ),
    );
  }

  /// Books [time]: for the client named, the person's own appointment moved, or one for the person. Booked, the page
  /// goes back (the desk's panel closes); refused, the next free times the server names are offered; an answer that
  /// never came offers to send the same request again.
  Future<void> _book(BuildContext context, FreeTime time) async {
    final l10n = context.l10n;
    _pick(() {}, time: time, sending: true);
    final commands = ref.read(sessionBookingCommandsProvider);
    final moving = widget.moving;
    final client = _client?.choice;
    // the person booking for themselves; when booking for a client, the staff member whose own bookings are read again
    final memberId = ref.read(myMemberProvider).value?.id;
    final practitionerId = _practitionerId;
    if (widget.forClient && (client == null || practitionerId == null)) {
      _pick(() {}, time: time);
      AppSnack.error(context, l10n.sessionClientNameNeeded);
      return;
    }
    final outcome = client != null && practitionerId != null
        ? await commands.bookForClient(
            widget.workspaceId,
            serviceId: _service.id,
            practitionerId: practitionerId,
            startsAt: time.startsAt,
            client: client,
          )
        : moving != null
        ? await commands.rescheduleAppointment(
            widget.workspaceId,
            bookingId: moving,
            practitionerId: _practitionerId,
            startsAt: time.startsAt,
          )
        : await commands.bookAppointment(
            widget.workspaceId,
            serviceId: _service.id,
            practitionerId: _practitionerId,
            startsAt: time.startsAt,
            memberId: memberId ?? '',
          );
    if (!context.mounted) return;
    ref
      ..invalidate(freeTimesProvider)
      ..invalidate(appointmentSessionsProvider);
    switch (outcome) {
      case SessionCommandDone(:final answer):
        _pick(() {});
        ref
          ..invalidate(upcomingSessionsProvider(widget.workspaceId))
          ..invalidate(rosterDayProvider);
        if (memberId != null) {
          ref.invalidate(memberSessionBookingsProvider((workspaceId: widget.workspaceId, memberId: memberId)));
        }
        if (client != null) {
          // the first booking puts them on the page of the clients
          ref.invalidate(deskCustomersProvider(widget.workspaceId));
          _toldBookedFor(context, client.display, answer);
        } else if (moving != null) {
          // the answer names a deposit only while its place is held for it
          final deposit = answer.deposit != null || answer.heldUntil != null;
          AppSnack.success(context, deposit ? l10n.appointmentMovedWithDeposit : l10n.appointmentMoved);
        } else {
          _toldBooked(context, answer);
        }
        if (widget.desk case final desk?) {
          desk.onBooked(time.startsAt);
        } else if (context.canPop()) {
          ref.read(appointmentBookedAtProvider.notifier).tell(time.startsAt);
          context.pop();
        }
      case SessionCommandRefused(:final error):
        _pick(() {}, next: nextFreeTimesOf(refusalCodeOf(error).details));
        AppSnack.error(context, knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed);
      case SessionCommandLost():
        _pick(() {}, time: time);
        AppSnack.error(
          context,
          l10n.sessionBookingLost,
          action: SnackBarAction(
            key: const ValueKey('appointment-send-again'),
            label: l10n.sessionBookingSendAgain,
            onPressed: () => _book(context, time),
          ),
        );
    }
  }
}
