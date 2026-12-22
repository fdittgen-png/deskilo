// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet a room is reserved with, and a reservation moved: what the room is for (asked, never chosen beforehand), for
// whom when a manager reserves, the day and the hours, then every room at that time, the free ones to choose from and the
// others greyed with what keeps them. One confirmation makes one reservation, also tapped twice or asked again after an
// answer that never came; a refusal stays in the sheet in its own words.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/operation_context_providers.dart';
import '../application/session_room_reservation_commands.dart';
import '../domain/session_room_hire.dart' show RoomHireAsk;
import '../domain/session_room_reservations.dart';
import '../providers/session_room_hire_providers.dart';
import '../providers/session_room_reservation_providers.dart';
import 'session_room_hold_words.dart';
import 'session_room_reserve_fields.dart';
import 'session_timetable_fields.dart' show timetableDayStart;
import 'widgets/session_room_hire_lines.dart';

/// The longest note a reservation carries, as the server counts it.
const _noteMax = 200;

/// The sheet a room is reserved in, or a reservation moved.
abstract final class RoomReserveSheet {
  /// Opens the sheet on [day] (a business date), or on the reservation [moving], which must carry its details; true when it
  /// was reserved or moved.
  static Future<bool> open(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required DateTime day,
    RoomHold? moving,
  }) async {
    final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
    if (calendar == null) return false;
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final draft = switch (moving?.details) {
      final held? => RoomReserveDraft.moving(moving!.roomId, held, calendar),
      null => RoomReserveDraft.on(day, startMinute: timetableDayStart(ref), now: calendar.wall(ref.read(clockProvider).now())),
    };
    final note = TextEditingController();
    return showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: moving == null ? l10n.sessionRoomReserveAction : l10n.sessionRoomMoveAction,
        submitLabel: moving == null ? l10n.sessionRoomReserveSubmit : l10n.sessionRoomMoveSubmit,
        submitKey: const ValueKey('room-reserve-submit'),
        onDispose: note.dispose,
        validate: () => _problems(ref, l10n, workspaceId, draft, calendar),
        onSubmit: () => _send(ref, l10n, format, workspaceId, draft..note = note.text, calendar),
        builder: (context, refresh) => [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(draft.waitsForSomebody ? l10n.sessionRoomMoveWaits : l10n.sessionRoomReserveLead,
                    key: const ValueKey('room-reserve-lead')),
              ),
              HelpDot(l10n.sessionRoomReserveAction, anchor: HelpAnchor.sessionRoomReserve),
            ],
          ),
          const FormGap(),
          if (moving == null) ...[
            _Asked(workspaceId: workspaceId, draft: draft, refresh: refresh),
            const FormGap(),
          ],
          RoomReserveTimes(draft: draft, refresh: refresh),
          const FormGap(),
          RoomReserveRooms(
            check: draft.check(workspaceId, calendar),
            draft: draft,
            refresh: refresh,
          ),
          RoomReservePrice(ask: draft.hire(workspaceId, calendar)),
          if (moving == null) ...[
            const FormGap(),
            AppTextField(
              key: const ValueKey('room-reserve-note'),
              controller: note,
              label: l10n.sessionRoomReserveNote,
              helper: l10n.sessionRoomReserveNoteHelper,
              maxLength: _noteMax,
              textCapitalization: TextCapitalization.sentences,
            ),
          ],
        ],
      ),
    );
  }
}

/// What the form names before anything is sent: the purpose, whom it is for, the day, the hours, the room. A room that
/// was read as taken names what takes it.
FieldErrors _problems(WidgetRef ref, AppLocalizations l10n, String ws, RoomReserveDraft draft, WorkspaceCalendar calendar) {
  final options = ref.read(roomReserveOptionsProvider(ws)).value;
  final check = draft.check(ws, calendar);
  final rooms = check == null ? null : ref.read(roomAvailabilityProvider(check)).value;
  final room = rooms?.where((r) => r.roomId == draft.roomId).firstOrNull;
  return {
    if (draft.purpose == null) RoomReserveDraft.purposeField: l10n.sessionRoomPurposeNeeded,
    if (draft.purpose != null && draft.asksPractitioner && draft.practitionerId == null)
      RoomReserveDraft.practitionerField: (options?.forAnyone ?? false)
          ? l10n.sessionTimetableChoosePractitioner
          : l10n.refusalSessionRoomReserveNotOwn,
    if (draft.dayRead.problem case final p?)
      RoomReserveDraft.dayField: dateInputProblemText(l10n, p)
    else if (draft.dayRead.date == null)
      RoomReserveDraft.dayField: l10n.dateFieldRequired,
    if (!draft.ordered) RoomReserveDraft.timesField: l10n.sessionRoomTimesOrder,
    if (check != null)
      if (room == null)
        RoomReserveDraft.roomField: l10n.sessionRoomNeeded
      else if (!room.free)
        RoomReserveDraft.roomField: roomNotFreeWords(l10n, room)
      else if (_priceUnread(ref, draft.hire(ws, calendar)))
        RoomReserveDraft.priceField: l10n.sessionRoomHireUnread,
  };
}

/// Whether [ask] has a price to be read that is not known: nobody reserves a room before they saw what it costs.
bool _priceUnread(WidgetRef ref, RoomHireAsk? ask) =>
    ask != null &&
    ref.read(roomsHiredOutProvider) &&
    switch (ref.read(roomHireQuoteProvider(ask))) {
      final quote => quote is! AsyncData || quote.isLoading,
    };

/// What to say when the price of [ask] is no longer the one that was read; null when it is. It is asked again just before
/// the reservation is sent: the sheet may have stood open while the business changed its prices.
Future<String?> _priceChanged(WidgetRef ref, AppLocalizations l10n, RoomHireAsk? ask) async {
  if (ask == null || !ref.read(roomsHiredOutProvider)) return null;
  final read = ref.read(roomHireQuoteProvider(ask)).value;
  try {
    final now = await ref.refresh(roomHireQuoteProvider(ask).future);
    return read != null && read.sameAs(now) ? null : l10n.sessionRoomHireChanged;
  } on Object catch (error, st) {
    TraceLogger.instance.warn('sessions', 'the price of a room could not be read again', error: error, stackTrace: st);
    return knownRefusalText(l10n, error) ?? l10n.sessionRoomHireUnread;
  }
}

/// The reservation or the move sent once: null when it was made, else what to say above the buttons.
Future<String?> _send(
  WidgetRef ref,
  AppLocalizations l10n,
  AppFormat format,
  String workspaceId,
  RoomReserveDraft draft,
  WorkspaceCalendar calendar,
) async {
  final (:from, :to) = draft.span(calendar)!;
  final changed = await _priceChanged(ref, l10n, draft.hire(workspaceId, calendar));
  if (changed != null || !ref.context.mounted) return changed;
  final commands = ref.read(sessionRoomReservationCommandsProvider);
  final outcome = await switch (draft.movingId) {
    final id? => commands.move(workspaceId, reservationId: id, roomId: draft.roomId!, startsAt: from, endsAt: to),
    null => commands.reserve(
      workspaceId,
      RoomReserveRequest(
        roomId: draft.roomId!,
        purpose: draft.purpose!,
        startsAt: from,
        endsAt: to,
        practitionerId: draft.purpose == RoomPurpose.notBookable ? null : draft.practitionerId,
        note: draft.note,
      ),
    ),
  };
  if (!ref.context.mounted) return null;
  String hours(DateTime a, DateTime b) => roomHoursWords(format, a, b, dateOf: calendar.dateOf, day: true);
  // whatever was answered, the rooms and the holds read before it are old
  ref
    ..invalidate(sessionRoomHoldsProvider)
    ..invalidate(roomAvailabilityProvider)
    ..invalidate(roomHireRecordProvider);
  switch (outcome) {
    case RoomCommandDone(:final answer):
      final when = hours(answer.startsAt ?? from, answer.endsAt ?? to);
      AppSnack.success(ref.context, switch ((draft.movingId != null, answer.pending)) {
        (false, false) => l10n.sessionRoomReserved(when),
        (false, true) => l10n.sessionRoomRequested(when),
        (true, false) => l10n.sessionRoomMoved(when),
        (true, true) => l10n.sessionRoomMovedWaits(when),
      });
      return null;
    case RoomCommandRefused(:final error):
      return knownRefusalText(l10n, error) ?? l10n.sessionRoomReserveFailed;
    case RoomCommandLost():
      return l10n.sessionRoomReserveLost;
    case RoomCommandEarlierMade(:final answer):
      return l10n.sessionRoomReserveEarlier(hours(answer.startsAt ?? from, answer.endsAt ?? to));
  }
}

/// What the room is for and, for whoever reserves for anyone, for whom: read before they are asked, since who the caller
/// is decides what may be chosen.
class _Asked extends ConsumerWidget {
  const _Asked({required this.workspaceId, required this.draft, required this.refresh});

  final String workspaceId;
  final RoomReserveDraft draft;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<RoomReserveOptions>.part(
    value: ref.watch(roomReserveOptionsProvider(workspaceId)),
    onRetry: () => ref.invalidate(roomReserveOptionsProvider(workspaceId)),
    data: (options) => RoomReserveAsked(workspaceId: workspaceId, options: options, draft: draft, refresh: refresh),
  );
}
