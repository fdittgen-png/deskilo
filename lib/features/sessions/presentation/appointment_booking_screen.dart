// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- booking an appointment: the person picks a service, a practitioner or anyone, a day and one of the
// free times the server computes (1176), then confirms. The server decides every free time; a time taken meanwhile is
// refused with the next free times, offered here at once. An answer that never came is sent again with the same request
// (it is never booked twice). Times are the business's, on its clock.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../application/session_booking_commands.dart';
import '../domain/appointments.dart';
import '../providers/session_booking_providers.dart';

class AppointmentBookingScreen extends ConsumerWidget {
  const AppointmentBookingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.appointmentTitle),
        actions: [HelpDot(l10n.appointmentTitle, anchor: HelpAnchor.sessionAppointments)],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : AsyncReadBody(
              value: ref.watch(appointmentServicesProvider(workspaceId)),
              onRetry: () => ref.invalidate(appointmentServicesProvider(workspaceId)),
              data: (services) => services.isEmpty
                  ? Center(child: Text(l10n.appointmentNoServices, key: const ValueKey('appointment-no-services')))
                  : _Picker(workspaceId: workspaceId, memberId: memberId, services: services),
            ),
    );
  }
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.workspaceId, required this.memberId, required this.services});

  final String workspaceId;
  final String memberId;
  final List<AppointmentService> services;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

/// How many days ahead the picker offers (the server still decides which hold free times).
const _daysOffered = 14;

class _PickerState extends ConsumerState<_Picker> {
  late AppointmentService _service = widget.services.first;

  /// null: anyone.
  String? _practitionerId;
  DateTime? _day;
  FreeTime? _time;

  /// The next free times a refusal named, offered until another pick.
  List<FreeTime> _next = const [];
  bool _sending = false;

  void _pick(void Function() change) => setState(() {
    change();
    _time = null;
    _next = const [];
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final today = DateUtils.dateOnly(format.wall(ref.watch(clockProvider).now()));
    final day = _day ?? today;
    return ListView(
      padding: AppSpacing.gutterAll,
      children: [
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
                  _practitionerId = null;
                }),
              ),
          ],
        ),
        const FormGap(),
        Text(l10n.appointmentPractitioner, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _daysOffered; i++)
                if (DateTime(today.year, today.month, today.day + i) case final d)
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
                  key: ValueKey('appointment-next-${t.startsAt.toUtc().toIso8601String()}'),
                  label: Text(format.datesAndTime(DateShape.weekdayMonthDay, t.startsAt)),
                  onPressed: () => setState(() {
                    _day = DateUtils.dateOnly(format.wall(t.startsAt));
                    _time = t;
                    _next = const [];
                  }),
                ),
            ],
          ),
        ],
        const FormGap.large(),
        FilledButton(
          key: const ValueKey('appointment-confirm'),
          onPressed: _time == null || _sending ? null : () => _book(context),
          child: Text(switch (_time) {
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
                    onSelected: (_) => setState(() => _time = t),
                  ),
              ],
            ),
    );
  }

  Future<void> _book(BuildContext context) async {
    final time = _time;
    if (time == null) return;
    final l10n = context.l10n;
    setState(() => _sending = true);
    final outcome = await ref.read(sessionBookingCommandsProvider).bookAppointment(
      widget.workspaceId,
      serviceId: _service.id,
      practitionerId: _practitionerId,
      startsAt: time.startsAt,
      memberId: widget.memberId,
    );
    if (!context.mounted) return;
    setState(() => _sending = false);
    ref.invalidate(freeTimesProvider);
    switch (outcome) {
      case SessionCommandDone():
        ref
          ..invalidate(upcomingSessionsProvider(widget.workspaceId))
          ..invalidate(memberSessionBookingsProvider((workspaceId: widget.workspaceId, memberId: widget.memberId)));
        AppSnack.success(context, l10n.appointmentBooked);
        if (context.canPop()) context.pop();
      case SessionCommandRefused(:final error):
        setState(() {
          _time = null;
          _next = nextFreeTimesOf(refusalCodeOf(error).details);
        });
        AppSnack.error(context, knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed);
      case SessionCommandLost():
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
