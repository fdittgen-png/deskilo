// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A request for time away names the person who will be away, also when somebody else asked, and never a reason.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('who will be away is named, not who asked for them', () {
    final line = eventLine(
      AppLocalizationsEn(),
      WorkspaceEvent(
        id: 'e',
        workspaceId: 'w',
        type: EventType.memberAbsence,
        action: EventAction.created,
        actorMemberId: 'planner',
        subjectMemberId: 'dalia',
        payload: const {},
        status: EventStatus.pending,
        createdAt: DateTime.utc(2026, 12, 22),
      ),
      const {'planner': 'Mara', 'dalia': 'Dalia'},
      const {},
      MoneyFormat('EUR', locale: 'en'),
    );
    expect(line, 'Dalia will be away');
  });
}
