// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk hands an appointment to another practitioner, at the same time: a short form with whom it goes to and the
// room (its own, or another free one of the same kind). The practitioners offered are those who give the service; the
// server judges the rest -- whether they work and are free then, whether the room is free -- and a refusal is said in
// the desk's words, naming the practitioner, the service and the time, with the practitioner's next free time when the
// server names one. Nothing changes on a refusal: the appointment stays where it was.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/providers/activity_words_provider.dart';
import '../application/appointment_reassign_commands.dart';
import '../domain/appointment_reassign.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_refusal.dart';
import '../domain/session_resources.dart';
import '../domain/timetable_field_refusal.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_providers.dart' show sessionRoomsProvider;

/// The fields of the form, by the key their problems are shown under.
const _practitionerField = 'practitioner';
const _roomField = 'room';

/// The desk's reassignment of one appointment.
abstract final class AppointmentReassignSheet {
  /// Hands [session] of [workspaceId] to another practitioner among those who give its service in [services]: reads
  /// the rooms first (without them, the appointment keeps its own), opens the form, and when it was done says so and
  /// reads the appointments again. Answers whether it was done.
  static Future<bool> open(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required BookableSession session,
    required List<AppointmentService> services,
  }) async {
    final l10n = context.l10n;
    final candidates = reassignCandidates(session, services);
    if (candidates.isEmpty) {
      AppSnack.error(context, l10n.appointmentReassignNobody);
      return false;
    }
    List<SessionRoom> rooms;
    try {
      rooms = reassignRooms(session, await ref.read(sessionRoomsProvider(workspaceId).future));
    } on Object catch (e, st) {
      // the rooms unread, the appointment keeps its own: the server keeps it when none is named
      TraceLogger.instance.warn('sessions', 'the rooms for a reassignment could not be read', error: e, stackTrace: st);
      rooms = const [];
    }
    if (!context.mounted) return false;
    final format = businessClockFormatOf(context);
    final form = _ReassignForm(workspaceId, session, candidates, rooms, format);
    final done = await showScopedFormSheet(
      context,
      (ref) => form.sheet(
        ref.read(appointmentReassignCommandsProvider),
        l10n,
        ref.watch(serviceActivityWordsProvider(workspaceId)).of(session.serviceId),
      ),
    );
    if (!done || !context.mounted) return false;
    ref.invalidate(appointmentSessionsProvider);
    AppSnack.success(context, l10n.appointmentReassignDone(session.serviceName, form.chosenName), replace: true);
    return true;
  }
}

/// The state of the form while it is open: whom the appointment goes to and the room.
class _ReassignForm {
  _ReassignForm(this.workspaceId, this.session, this.candidates, this.rooms, this.format)
    : _practitioner = candidates.length == 1 ? candidates.single.id : null,
      _room = rooms.firstOrNull?.id;

  final String workspaceId;
  final BookableSession session;
  final List<AppointmentPractitioner> candidates;

  /// The rooms offered, the appointment's own first; empty when it keeps its own without a choice.
  final List<SessionRoom> rooms;
  final AppFormat format;
  String? _practitioner;
  String? _room;

  /// The field the last refusal is about, with its words; null when it is about the whole.
  MapEntry<String, String>? _refusedField;

  /// The name of the practitioner chosen, for the words that say what was done.
  String get chosenName => candidates.where((p) => p.id == _practitioner).firstOrNull?.name ?? '';

  /// The sheet of the reassignment, sent through [commands]; the field says who gives it in the words of the [activity],
  /// and the sentences beside it then name nobody.
  AppFormSheet sheet(AppointmentReassignCommands commands, AppLocalizations l10n, ActivityWords? activity) => AppFormSheet(
    title: l10n.appointmentReassignAction,
    submitLabel: l10n.appointmentReassignAction,
    submitKey: const ValueKey('appointment-reassign-submit'),
    validate: () => {
      if (_practitioner == null)
        _practitionerField: activity == null
            ? l10n.appointmentReassignPractitionerMissing
            : l10n.appointmentReassignMissingActivity,
    },
    onSubmit: () => _send(commands, l10n),
    refusedFields: () => {if (_refusedField case final refused?) refused.key: refused.value},
    builder: (context, refresh) => [
      Text(
        (activity == null ? l10n.appointmentReassignNote : l10n.appointmentReassignNoteActivity)(
          session.serviceName,
          format.dates(DateShape.weekdayMonthDay).format(format.wall(session.startsAt)),
          format.time(session.startsAt),
        ),
      ),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('appointment-reassign-practitioner'),
        fieldKey: _practitionerField,
        label: lexiconText(
          context,
          key: 'sessionTimetablePractitioner',
          fallback: l10n.sessionTimetablePractitioner,
          activity: activity,
        ),
        value: _practitioner,
        items: [for (final p in candidates) (p.id, p.name)],
        itemKey: (id) => ValueKey('appointment-reassign-practitioner-$id'),
        onChanged: (id) {
          _practitioner = id;
          refresh();
        },
      ),
      if (rooms.length > 1) ...[
        const FormGap(),
        AppDropdownField<String>(
          key: const ValueKey('appointment-reassign-room'),
          fieldKey: _roomField,
          label: l10n.sessionTimetableRoom,
          value: _room,
          items: [
            for (final r in rooms) (r.id, r == rooms.first ? l10n.appointmentReassignKeepRoom(r.name) : r.name),
          ],
          itemKey: (id) => ValueKey('appointment-reassign-room-$id'),
          onChanged: (id) {
            _room = id;
            refresh();
          },
        ),
      ],
    ],
  );

  /// Sends the reassignment. The room is named only when another one was chosen: none named keeps the appointment's own.
  Future<String?> _send(AppointmentReassignCommands commands, AppLocalizations l10n) async {
    final to = candidates.firstWhere((p) => p.id == _practitioner), kept = rooms.firstOrNull;
    final refused = await commands.send(workspaceId, (
      sessionId: session.id,
      practitionerId: to.id,
      roomId: _room == kept?.id ? null : _room,
    ));
    _refusedField = null;
    if (refused == null) return null;
    final words = reassignRefusalText(l10n, format, refused, session, to.name, roomKind: kept?.kind.trim() ?? '');
    if (_fieldOf(refused) case final field?) _refusedField = MapEntry(field, words);
    return words;
  }

  /// The field [refused] is about: whom it goes to, or the room where one can be chosen; null for any other.
  String? _fieldOf(Object refused) {
    final (:code, :details) = refusalCodeOf(refused);
    if (code != DkCode.dko02) return null;
    return switch (TimetableFieldRefusal.of(details)?.fieldKey) {
      _roomField when rooms.length > 1 => _roomField,
      _practitionerField => _practitionerField,
      _ => null,
    };
  }
}

/// Why [session] did not go to the practitioner [name], in the desk's words; [roomKind] is the kind of room it needs, where
/// that is known.
String reassignRefusalText(
  AppLocalizations l10n,
  AppFormat format,
  Object refused,
  BookableSession session,
  String name, {
  String roomKind = '',
}) =>
    _refusalWords(l10n, format, refused, session, name, roomKind) ??
    serverAnswerText(l10n, refused) ??
    knownRefusalText(l10n, refused) ??
    l10n.sessionSaveFailed;

/// A refusal the desk names in its own words: the practitioner [name] who does not give the service, who is not free then
/// (with their next free time), or no room free then; null for any other.
String? _refusalWords(
  AppLocalizations l10n,
  AppFormat format,
  Object error,
  BookableSession session,
  String name,
  String roomKind,
) {
  final (:code, :details) = refusalCodeOf(error);
  if (code != DkCode.dko08) return null;
  final at = format.time(session.startsAt);
  return switch (SessionRefusal.of(code, details).reason) {
    SessionBookingRefusal.notDelivered => l10n.appointmentReassignNotDelivered(name, session.serviceName),
    SessionBookingRefusal.practitionerBusy => switch (reassignNextFree(details)) {
      final next? => l10n.appointmentReassignBusyNext(name, at, _when(format, next, session)),
      null => l10n.appointmentReassignBusy(name, at),
    },
    SessionBookingRefusal.noRoom when roomKind.isNotEmpty => l10n.appointmentReassignNoRoomOfKind(
      roomKind.toLowerCase(),
      at,
    ),
    SessionBookingRefusal.noRoom => l10n.appointmentReassignNoRoom(at),
    _ => null,
  };
}

/// A next free time: its hour on the appointment's own day, its day and hour on another.
String _when(AppFormat format, DateTime next, BookableSession session) {
  final day = format.dates(DateShape.weekdayMonthDay);
  final sameDay = day.format(format.wall(next)) == day.format(format.wall(session.startsAt));
  return sameDay ? format.time(next) : '${day.format(format.wall(next))} ${format.time(next)}';
}
