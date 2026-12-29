// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever approves a cancellation reads where the goods were said to be; where nobody was asked, the line stands as before.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();

/// The line of a cancellation that waits, with [goods] as the answers.
String _line(Object? goods) => eventLine(
  _en,
  WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws',
    type: EventType.invoiceVoid,
    action: EventAction.created,
    actorMemberId: 'ana',
    subjectMemberId: 'bea',
    payload: {'number': 'F-1', 'goods': ?goods},
    status: EventStatus.pending,
    createdAt: DateTime.utc(2026, 12, 20),
  ),
  const {'ana': 'Ana', 'bea': 'Bea'},
  const {},
  MoneyFormat('EUR', locale: null),
);

void main() {
  test('the answers for the goods stand under the line, each with its number of lines', () {
    final said = _line(const [
      {'line_id': 'a', 'goods': 'back'},
      {'line_id': 'b', 'goods': 'out'},
      {'line_id': 'c', 'goods': 'out'},
    ]);
    expect(said, startsWith(_line(null)));
    expect(said, contains(_en.eventVoidGoodsBack(1)));
    expect(said, contains(_en.eventVoidGoodsOut(2)));
  });

  test('without an answer nothing is said of goods', () {
    expect(_line(null), isNot(contains('\n')));
  });
}
