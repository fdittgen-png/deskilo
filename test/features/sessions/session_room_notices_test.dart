// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a practitioner is told when the business reserves a room for them or moves their reservation: the line names the
// room, the day and the hours on the business's clock in five languages, never a price, and leads to that reservation
// among their own rooms.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// A notice of [type] about the Treatment room, on Saturday 19 December from 9:00 to 12:00 in Berlin.
WorkspaceEvent _notice(EventType type, {Map<String, Object?>? payload}) => WorkspaceEvent(
  id: 'e1',
  workspaceId: 'ws',
  type: type,
  action: EventAction.created,
  actorMemberId: 'emil',
  subjectMemberId: 'emil',
  payload: payload ??
      {
        'room_reservation_id': 'r 1',
        'room': 'Treatment room',
        'starts_at': '2026-12-19T08:00:00Z',
        'ends_at': '2026-12-19T11:00:00Z',
      },
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 12, 18),
);

Future<String> _line(EventType type, String locale) async => eventLine(
  await AppLocalizations.delegate.load(Locale(locale)),
  _notice(type),
  const {'emil': 'Emil'},
  const {},
  MoneyFormat('EUR', locale: null),
  format: AppFormat(locale: locale, currencyCode: 'EUR', clock: ClockPref.h24),
);

void main() {
  setUpAll(initializeDateFormatting);
  setUp(() => WorkspaceTime.install('Europe/Berlin'));
  tearDown(WorkspaceTime.reset);

  test('the notice names the room and its hours on the business clock, in five languages', () async {
    const said = {
      'en': ('A room was reserved for you', 'Your room reservation was moved'),
      'de': ('Für Sie wurde ein Raum reserviert', 'Ihre Raumreservierung wurde verschoben'),
      'fr': ('Une salle a été réservée pour vous', 'Votre réservation de salle a été déplacée'),
      'es': ('Se ha reservado una sala para usted', 'Se ha movido su reserva de sala'),
      'it': ('È stata prenotata una sala per lei', 'La sua prenotazione della sala è stata spostata'),
    };
    for (final MapEntry(key: locale, value: (reserved, moved)) in said.entries) {
      for (final (type, words) in [(EventType.sessionRoomReserved, reserved), (EventType.sessionRoomMoved, moved)]) {
        final line = await _line(type, locale);
        expect(line, allOf(startsWith(words), contains('Treatment room'), contains('19'), contains('9:00'), contains('12:00')),
            reason: locale);
        expect(line, isNot(anyOf(contains('€'), contains('EUR'))), reason: locale);
      }
    }
  });

  test('it leads to the reservation, in its week', () {
    final to = Uri.parse(eventDestination(_notice(EventType.sessionRoomMoved))!);
    expect(to.path, '/sessions/my-rooms');
    expect(to.queryParameters, {'reservation': 'r 1', 'at': '2026-12-19T08:00:00.000Z'});
    expect(eventDestination(_notice(EventType.sessionRoomReserved, payload: const {})), '/sessions/my-rooms');
  });

  test('the server\'s words are the app\'s', () {
    expect(EventType.fromDb('session_room_reserved'), EventType.sessionRoomReserved);
    expect(EventType.fromDb('session_room_moved'), EventType.sessionRoomMoved);
  });
}
