// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person is told when a colleague links them to a teacher, or takes the link back: the line names the teacher in five
// languages, and the link leads to their own classes while it stands.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_session_room_line.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// The notice that the reader is linked to the teacher Mila, or no longer is.
WorkspaceEvent _notice({required bool linked, Map<String, Object?>? payload}) => WorkspaceEvent(
  id: 'e1',
  workspaceId: 'ws',
  type: EventType.fromDb('session_teacher_account'),
  action: EventAction.created,
  actorMemberId: 'ana',
  subjectMemberId: 'ana',
  payload: payload ?? {'practitioner_id': 'p1', 'practitioner': 'Mila', 'linked': linked},
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 12, 18),
);

void main() {
  test('the notice names the teacher in five languages, linked or no longer', () async {
    for (final locale in ['en', 'de', 'fr', 'es', 'it']) {
      final l10n = await AppLocalizations.delegate.load(Locale(locale));
      final linked = teacherAccountLine(l10n, _notice(linked: true));
      final unlinked = teacherAccountLine(l10n, _notice(linked: false));
      expect(linked, contains('Mila'), reason: locale);
      expect(unlinked, contains('Mila'), reason: locale);
      expect(unlinked, isNot(linked), reason: locale);
      expect(teacherAccountLine(l10n, _notice(linked: true, payload: const {})), l10n.eventTypeSessionTeacherAccount);
    }
  });

  test('a link leads to their own classes, a link taken back nowhere', () {
    expect(eventDestination(_notice(linked: true)), Routes.sessionRoster);
    expect(eventDestination(_notice(linked: false)), isNull);
  });
}
