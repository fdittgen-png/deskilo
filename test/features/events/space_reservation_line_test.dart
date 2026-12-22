// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4825 -- a request for a whole space names who asked and which place, never
// the bare type ("Whole-space reservations · created").
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceEvent _request() => WorkspaceEvent(
  id: 'e1',
  workspaceId: 'ws-1',
  type: EventType.spaceReservation,
  action: EventAction.created,
  actorMemberId: 'bruno',
  subjectMemberId: 'bruno',
  payload: const {'office_id': 'room-1'},
  status: EventStatus.pending,
  createdAt: DateTime.utc(2026, 5, 13),
);

void main() {
  test('a whole-space request names who asked and the place', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final line = eventLine(
      en,
      _request(),
      const {'bruno': 'Bruno Kessler'},
      const {'room-1': 'Meeting room'},
      MoneyFormat('EUR', locale: null),
    );
    expect(line, 'Bruno Kessler asked to book the whole of Meeting room');
  });

  test('a room reservation names who asks, the room and whom it is for when somebody else asks', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    String line(String actor) => eventLine(
      en,
      _request().copyWith(
        type: EventType.sessionRoomReservation,
        actorMemberId: actor,
        payload: const {'room': 'Quiet room'},
      ),
      const {'bruno': 'Bruno Kessler', 'ada': 'Ada Lind'},
      const {},
      MoneyFormat('EUR', locale: null),
    );
    expect(line('bruno'), 'Bruno Kessler asks to reserve Quiet room');
    expect(line('ada'), allOf(startsWith('Ada Lind asks to reserve Quiet room'), contains('Bruno Kessler')));
  });
}
