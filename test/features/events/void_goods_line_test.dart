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
String _line(Object? goods, {Map<String, Object?>? opened}) => eventLine(
  _en,
  WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws',
    type: EventType.invoiceVoid,
    action: EventAction.created,
    actorMemberId: 'ana',
    subjectMemberId: 'bea',
    payload: {'number': 'F-1', 'goods': ?goods, 'order_opened_again': ?opened},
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

  test('the answers for a credit note stand there in their own words', () {
    final said = _line(const [
      {'line_id': 'a', 'goods': 'here'},
      {'line_id': 'b', 'goods': 'here'},
      {'line_id': 'c', 'goods': 'gone'},
    ]);
    expect(said.split('\n').skip(1), [_en.eventVoidGoodsHere(2), _en.eventVoidGoodsGone(1)]);
  });

  test('both answers of one credit note stand in one event, however they are ordered', () {
    final said = _line(const [
      {'line_id': 'c', 'goods': 'gone'},
      {'line_id': 'a', 'goods': 'here'},
    ]);
    expect(said.split('\n'), [_line(null), _en.eventVoidGoodsHere(1), _en.eventVoidGoodsGone(1)]);
  });

  test('an order opened again is said as that, and not as another cancellation', () {
    expect(_line(null, opened: const {'order_id': 'o-1', 'number': 'O-7'}), _en.eventOrderOpenAgain('O-7'));
  });

  test('without an answer nothing is said of goods', () {
    expect(_line(null), isNot(contains('\n')));
  });
}
