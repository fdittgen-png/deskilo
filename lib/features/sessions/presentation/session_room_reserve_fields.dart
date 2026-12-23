// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of the sheet a room is reserved with: what is typed and chosen so far, the purpose and for whom, the day and
// the hours, and the rooms at that time.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/date_field.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/radio_row.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_room_hire.dart' show RoomHireAsk;
import '../domain/session_room_reservations.dart';
import '../providers/session_providers.dart' show sessionPractitionersProvider;
import '../providers/session_room_reservation_providers.dart';
import 'session_room_hold_words.dart' show roomPurposeWords;
import 'session_room_refusal_words.dart';

const _hour = Duration.minutesPerHour;

/// The reservation as the sheet holds it while it is open.
class RoomReserveDraft {
  /// A new reservation on [day], an hour from [startMinute], or from the next full hour when [now] is past that today.
  factory RoomReserveDraft.on(DateTime day, {required int startMinute, required DateTime now}) {
    final today = now.year == day.year && now.month == day.month && now.day == day.day;
    final next = (now.hour + 1) * _hour;
    final start = today && next > startMinute ? next : startMinute;
    // the last hour of the day when none is left after it
    final from = start > Duration.minutesPerDay - _hour ? Duration.minutesPerDay - _hour : start;
    return RoomReserveDraft._(day: day, startMinute: from, endMinute: (from + _hour) % Duration.minutesPerDay);
  }

  /// The reservation [held] of the room [roomId], to be moved: its room, day and hours as they are.
  factory RoomReserveDraft.moving(String roomId, RoomHoldDetails held, WorkspaceCalendar calendar) {
    int minuteOf(DateTime at) => calendar.wall(at).hour * _hour + calendar.wall(at).minute;
    final first = calendar.dateOf(held.startsAt), last = calendar.dateOf(held.endsAt);
    final end = minuteOf(held.endsAt);
    final nights = DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;
    return RoomReserveDraft._(
      day: first,
      startMinute: minuteOf(held.startsAt),
      endMinute: end,
      // an end at midnight is the end of the day before
      nights: end == 0 ? nights - 1 : nights,
      movingId: held.reservationId,
      waitsForSomebody: held.state == RoomReservationState.requested,
    )
      ..purpose = held.purpose ?? RoomPurpose.business
      ..roomId = roomId;
  }

  RoomReserveDraft._({
    required DateTime day,
    required this.startMinute,
    required this.endMinute,
    this.nights = 0,
    this.movingId,
    this.waitsForSomebody = false,
  }) : dayRead = (date: day, problem: null);

  static const purposeField = 'roomPurpose';
  static const practitionerField = 'roomPractitioner';
  static const dayField = 'roomDay';
  static const timesField = 'roomTimes';
  static const roomField = 'roomRoom';
  static const priceField = 'roomPrice';

  /// The reservation moved; null for a new one.
  final String? movingId;

  /// Whether the reservation moved is a request nobody decided yet.
  final bool waitsForSomebody;

  /// How many midnights the reservation spans: a block of several days keeps its length when it is moved.
  final int nights;

  RoomPurpose? purpose;
  String? practitionerId;

  /// The day as its field reads: a date, a problem, or neither when it is empty.
  DateRead dayRead;

  /// Minutes after midnight; an end of 0 is the end of the day.
  int startMinute, endMinute;
  String? roomId;

  /// What the reservation says beside it; read from its field when it is sent.
  String note = '';

  /// Whether the reservation is for a practitioner, so somebody has to be one.
  bool get asksPractitioner => movingId == null && purpose != RoomPurpose.notBookable;

  int get _lastMinute => endMinute == 0 ? Duration.minutesPerDay : endMinute;

  /// Whether it ends after it starts.
  bool get ordered => nights > 0 || _lastMinute > startMinute;

  /// The instants it runs between on the business's clock; null while the day or the hours cannot be read.
  ({DateTime from, DateTime to})? span(WorkspaceCalendar calendar) {
    final day = dayRead.date;
    if (day == null || !ordered) return null;
    DateTime at(int days, int minute) =>
        calendar.at(day.year, day.month, day.day + days, minute ~/ _hour, minute % _hour);
    return (
      from: at(0, startMinute),
      to: endMinute == 0 ? at(nights + 1, 0) : at(nights, endMinute),
    );
  }

  /// What the rooms are asked; null until the purpose and the time are known.
  RoomCheck? check(String workspaceId, WorkspaceCalendar calendar) => switch ((purpose, span(calendar))) {
    (final p?, final s?) => (workspaceId: workspaceId, purpose: p, from: s.from, to: s.to, movingId: movingId),
    _ => null,
  };

  /// The question what it would cost its practitioner; null while there is none to ask: another purpose, or the room, the
  /// practitioner or the time still to choose.
  RoomHireAsk? hire(String workspaceId, WorkspaceCalendar calendar) =>
      switch ((purpose, roomId, span(calendar), movingId ?? practitionerId)) {
        (RoomPurpose.ownWork, final room?, final s?, final _?) => (
          workspaceId: workspaceId,
          roomId: room,
          from: s.from,
          to: s.to,
          practitionerId: practitionerId,
          reservationId: movingId,
        ),
        _ => null,
      };
}

/// Why [room] cannot be chosen, in the words a reservation of it would be refused with.
String roomNotFreeWords(AppLocalizations l10n, RoomAvailability room) => sessionRoomRefusalWords(l10n, room.refusal);

/// The purpose, never chosen beforehand, and for whoever reserves for anyone the practitioner. A block is offered only to
/// them.
class RoomReserveAsked extends ConsumerWidget {
  const RoomReserveAsked({
    required this.workspaceId,
    required this.options,
    required this.draft,
    required this.refresh,
    super.key,
  });

  final String workspaceId;
  final RoomReserveOptions options;
  final RoomReserveDraft draft;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionRoomPurposeTitle, style: Theme.of(context).textTheme.titleSmall),
        AppChoiceChips<RoomPurpose>(
          key: const ValueKey('room-reserve-purpose'),
          choices: [
            for (final p in RoomPurpose.values)
              if (options.forAnyone || p != RoomPurpose.notBookable)
                AppChoice(value: p, label: roomPurposeWords(l10n, p), key: ValueKey('room-reserve-purpose-${p.wire}')),
          ],
          selected: draft.purpose,
          onSelected: (p) {
            draft
              ..purpose = p
              ..practitionerId ??= options.practitionerId;
            refresh();
          },
        ),
        const FieldProblem(fieldKey: RoomReserveDraft.purposeField),
        if (options.forAnyone && draft.asksPractitioner)
          _practitioner(context, ref)
        // said under the purpose: there is no field to put it under
        else if (!options.forAnyone)
          const FieldProblem(fieldKey: RoomReserveDraft.practitionerField),
      ],
    );
  }

  Widget _practitioner(BuildContext context, WidgetRef ref) => AsyncReadBody.part(
    value: ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
    onRetry: () => ref.invalidate(sessionPractitionersProvider(workspaceId)),
    data: (all) {
      final offered = [for (final p in all) if (!p.retired) p]
        ..sort((a, b) => compareNames(a.displayName, b.displayName));
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: AppDropdownField<String>(
          key: const ValueKey('room-reserve-practitioner'),
          fieldKey: RoomReserveDraft.practitionerField,
          label: context.l10n.sessionTimetablePractitioner,
          value: offered.any((p) => p.id == draft.practitionerId) ? draft.practitionerId : null,
          items: [for (final p in offered) (p.id, p.displayName)],
          itemKey: (id) => ValueKey('room-reserve-practitioner-$id'),
          onChanged: (id) {
            draft.practitionerId = id;
            refresh();
          },
        ),
      );
    },
  );
}

/// The day, from when and until when.
class RoomReserveTimes extends StatelessWidget {
  const RoomReserveTimes({required this.draft, required this.refresh, super.key});

  final RoomReserveDraft draft;
  final VoidCallback refresh;

  /// Asks for a time of day, opened on [minute] after midnight and headed [label]; null when none was chosen.
  static Future<int?> pickMinute(BuildContext context, int minute, String label) async {
    final picked = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ _hour, minute: minute % _hour),
      helpText: label,
    );
    return picked == null ? null : picked.hour * _hour + picked.minute;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    String clock(int minute) => format.wallTime(DateTime(2000, 1, 1, minute ~/ _hour, minute % _hour));
    Widget time(String key, String label, int minute, ValueChanged<int> onPicked) => TextButton.icon(
      key: ValueKey(key),
      icon: const Icon(Icons.schedule_outlined),
      label: Text(label),
      onPressed: () async {
        final picked = await pickMinute(context, minute, label);
        if (picked == null) return;
        onPicked(picked);
        refresh();
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDateField(
          key: const ValueKey('room-reserve-day'),
          fieldKey: RoomReserveDraft.dayField,
          label: l10n.sessionRoomReserveDay,
          value: draft.dayRead.date,
          isRequired: true,
          onChanged: (read) {
            draft.dayRead = read;
            refresh();
          },
        ),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            time('room-reserve-from', l10n.sessionRoomReserveFrom(clock(draft.startMinute)), draft.startMinute,
                (m) => draft.startMinute = m),
            time('room-reserve-until', l10n.sessionRoomReserveUntil(clock(draft.endMinute)), draft.endMinute,
                (m) => draft.endMinute = m),
          ],
        ),
        const FieldProblem(fieldKey: RoomReserveDraft.timesField),
      ],
    );
  }
}

/// Every room at the time asked about: the free ones to choose from, the others greyed with what keeps them.
class RoomReserveRooms extends ConsumerWidget {
  const RoomReserveRooms({required this.check, required this.draft, required this.refresh, super.key});

  /// Null until the purpose and the time are known: the rooms cannot be judged before.
  final RoomCheck? check;
  final RoomReserveDraft draft;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final asked = check;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionTimetableRoom, style: Theme.of(context).textTheme.titleSmall),
        if (asked == null)
          Text(l10n.sessionRoomReserveRoomsLater, key: const ValueKey('room-reserve-rooms-later'))
        else
          AsyncReadBody<List<RoomAvailability>>.part(
            value: ref.watch(roomAvailabilityProvider(asked)),
            onRetry: () => ref.invalidate(roomAvailabilityProvider(asked)),
            refusal: (error) => knownRefusalText(l10n, error),
            data: (rooms) => rooms.isEmpty
                ? Text(l10n.sessionRoomReserveNoRooms, key: const ValueKey('room-reserve-rooms-none'))
                : _list(l10n, rooms),
          ),
        const FieldProblem(fieldKey: RoomReserveDraft.roomField),
      ],
    );
  }

  Widget _list(AppLocalizations l10n, List<RoomAvailability> rooms) => RadioGroup<String>(
    key: const ValueKey('room-reserve-rooms'),
    groupValue: draft.roomId,
    onChanged: (id) {
      draft.roomId = id;
      refresh();
    },
    child: Column(
      children: [
        for (final r in rooms)
          RadioRow<String>(
            key: ValueKey('room-reserve-room-${r.roomId}'),
            value: r.roomId,
            enabled: r.free,
            title: Text(r.name),
            subtitle: r.free
                ? (r.waits ? Text(l10n.sessionRoomHoldWaits) : null)
                : Text(roomNotFreeWords(l10n, r)),
          ),
      ],
    ),
  );
}
