// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- booking an appointment: the person picks a service, a practitioner or anyone, a day and one of the
// free times the server computes (1176), then confirms. The server decides every free time; a time taken meanwhile is
// refused with the next free times, offered here at once. An answer that never came is sent again with the same request
// (it is never booked twice). Times are the business's, on its clock. Opened to move an appointment ([moving]), it offers
// that appointment's service only and moves it to the time picked (1196); its deposit and price follow it.
// #4356 -- opened for a client ([forClient]), staff or a practitioner find the client by name or name a new one, and book
// with a practitioner they may book with (their own, unless they book for any practitioner): the server checks it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../money/providers/business_day_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../application/session_booking_commands.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart' show SessionBookingAnswer;
import '../providers/session_booking_providers.dart';
import '../providers/session_roster_providers.dart' show rosterDayProvider;
import 'session_client_picker.dart';

class AppointmentBookingScreen extends ConsumerWidget {
  const AppointmentBookingScreen({super.key, this.moving, this.serviceId, this.forClient = false});

  /// The query parameters that open it to move an appointment: the booking, and its service.
  static const moveQuery = 'move';
  static const serviceQuery = 'service';

  /// The booking moved to another time; null to book a new appointment.
  final String? moving;

  /// The service of the appointment moved: the only one offered while moving.
  final String? serviceId;

  /// #4356 -- booked for a client, not for oneself.
  final bool forClient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    final services = switch (workspaceId) {
      null => null,
      final ws when forClient => bookForClientOptionsProvider(ws),
      final ws => appointmentServicesProvider(ws),
    };
    return Scaffold(
      appBar: pageBar(
        context,
        title: forClient ? l10n.appointmentForClientAction : moving == null ? l10n.appointmentTitle : l10n.appointmentMoveTitle,
        actions: [
          if (forClient)
            HelpDot(l10n.appointmentForClientAction, anchor: HelpAnchor.sessionBookForClient)
          else
            HelpDot(l10n.appointmentTitle, anchor: HelpAnchor.sessionAppointments),
        ],
      ),
      body: workspaceId == null || services == null || (memberId == null && !forClient)
          ? const SizedBox.shrink()
          : AsyncReadBody(
              value: ref.watch(services),
              onRetry: () => ref.invalidate(services),
              data: (all) => switch ([for (final s in all) if (moving == null || s.id == serviceId) s]) {
                final services when services.isEmpty => Center(
                  child: Text(
                    forClient ? l10n.appointmentForClientNoServices : l10n.appointmentNoServices,
                    key: const ValueKey('appointment-no-services'),
                  ),
                ),
                final services => _Picker(
                  workspaceId: workspaceId,
                  memberId: memberId,
                  services: services,
                  moving: moving,
                  forClient: forClient,
                ),
              },
            ),
    );
  }
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({
    required this.workspaceId,
    required this.memberId,
    required this.services,
    this.moving,
    this.forClient = false,
  });

  final String workspaceId;

  /// The person booking for themselves; null when booking for a client.
  final String? memberId;
  final List<AppointmentService> services;
  final String? moving;
  final bool forClient;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

/// How many days ahead the picker offers (the server still decides which hold free times).
const _daysOffered = 14;

class _PickerState extends ConsumerState<_Picker> {
  late AppointmentService _service = widget.services.first;

  /// null: anyone. For a client, a practitioner is always named: the first one offered until another is picked.
  late String? _practitionerId = _firstFor(_service);

  /// #4356 -- the client booked for; null when booking for oneself.
  late final ClientPickerController? _client = widget.forClient ? ClientPickerController() : null;

  String? _firstFor(AppointmentService s) => widget.forClient ? s.practitioners.firstOrNull?.id : null;

  @override
  void dispose() {
    _client?.dispose();
    super.dispose();
  }
  DateTime? _day;
  FreeTime? _time;

  /// The next free times a refusal named, offered until another pick.
  List<FreeTime> _next = const [];
  bool _sending = false;

  /// One change of the picker: what it changes, the time picked with it (none: the times are read again) and the next
  /// free times a refusal named (gone with any pick).
  void _pick(void Function() change, {FreeTime? time, List<FreeTime> next = const [], bool sending = false}) =>
      setState(() {
        change();
        _time = time;
        _next = next;
        _sending = sending;
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    // the first day offered: today on the business's calendar
    final first = ref.watch(businessDayProvider);
    final day = _day ?? first;
    return ListView(
      padding: AppSpacing.gutterAll,
      children: [
        if (_client case final client?) ...[
          SessionClientPicker(workspaceId: widget.workspaceId, controller: client),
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
        Text(l10n.appointmentPractitioner, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            // #4356 -- for a client, a practitioner is always named
            if (!widget.forClient)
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
        _times(context, day),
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
          onPressed: _time == null || _sending ? null : () => _book(context),
          child: Text(switch (_time) {
            final t? when widget.moving != null =>
              l10n.appointmentMoveTo(format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
            final t? => l10n.appointmentConfirmAt(_service.name, format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
            null => l10n.appointmentConfirm,
          }),
        ),
      ],
    );
  }

  Widget _times(BuildContext context, DateTime day) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final key = (workspaceId: widget.workspaceId, serviceId: _service.id, practitionerId: _practitionerId, day: day);
    return AsyncReadBody.part(
      value: ref.watch(freeTimesProvider(key)),
      onRetry: () => ref.invalidate(freeTimesProvider(key)),
      data: (times) => times.isEmpty
          ? Text(l10n.appointmentNoTimes, key: const ValueKey('appointment-no-times'))
          : Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final t in times)
                  ChoiceChip(
                    key: ValueKey('appointment-time-${format.time(t.startsAt)}'),
                    label: Text(format.time(t.startsAt)),
                    selected: _time == t,
                    onSelected: (_) => _pick(() {}, time: t),
                  ),
              ],
            ),
    );
  }

  /// Booked; or, where the service asks a deposit, held until [SessionBookingAnswer.heldUntil] while its invoice is paid
  /// from the person's finances (#3637).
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

  Future<void> _book(BuildContext context) async {
    final time = _time;
    if (time == null) return;
    final l10n = context.l10n;
    _pick(() {}, time: time, sending: true);
    final commands = ref.read(sessionBookingCommandsProvider);
    final moving = widget.moving;
    final client = _client?.choice;
    final memberId = widget.memberId;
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
    ref.invalidate(freeTimesProvider);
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
          AppSnack.success(context, l10n.appointmentForClientBooked(client.display));
        } else if (moving != null) {
          AppSnack.success(context, l10n.appointmentMoved);
        } else {
          _toldBooked(context, answer);
        }
        if (context.canPop()) context.pop();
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
            onPressed: () => _book(context),
          ),
        );
    }
  }
}
