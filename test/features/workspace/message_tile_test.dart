// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One message, as every conversation draws it: an entry of the calendar, on the side of whoever wrote it.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/features/workspace/presentation/widgets/message_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape;

const _business = Color(0xFF7A3E9D);

Future<void> _pump(WidgetTester tester, List<Widget> tiles) => tester.pumpWidget(
  MaterialApp(
    theme: DeskiloTheme.light(),
    home: Scaffold(
      body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tiles),
    ),
  ),
);

MessageTile _tile(
  String words, {
  Key? key,
  bool mine = false,
  Color? color,
  bool follows = false,
  String? author,
  double widest = 300,
}) => MessageTile(
  key: key,
  mine: mine,
  widest: widest,
  color: color,
  follows: follows,
  author: author,
  time: '9:15 AM',
  words: Text(words),
);

void main() {
  testWidgets('mine has its band at the end in the colour of the app, another\'s at the start in its business\'s', (
    tester,
  ) async {
    await _pump(tester, [_tile('mine', mine: true, color: _business), _tile('theirs', color: _business), _tile('ours')]);
    final scheme = Theme.of(tester.element(find.text('mine'))).colorScheme;
    TileShape shape(String words) =>
        tester.widget(find.ancestor(of: find.text(words), matching: find.byType(TileShape)));
    expect((shape('mine').bandAtEnd, shape('mine').color), (true, scheme.primary));
    expect((shape('theirs').bandAtEnd, shape('theirs').color), (false, _business));
    expect((shape('ours').bandAtEnd, shape('ours').color), (false, scheme.outline), reason: 'between people');
  });

  testWidgets('one that follows stands closer and does without the name', (tester) async {
    await _pump(tester, [
      _tile('first', key: const ValueKey('a'), author: 'Ana'),
      _tile('second', key: const ValueKey('b'), author: 'Ana', follows: true),
      _tile('third', key: const ValueKey('c'), author: 'Bo'),
    ]);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bo'), findsOneWidget);
    Rect ground(String words) =>
        tester.getRect(find.ancestor(of: find.text(words), matching: find.byType(TileShape)));
    expect(ground('second').top - ground('first').bottom, lessThan(ground('third').top - ground('second').bottom));
    expect(ground('second').height, greaterThanOrEqualTo(40), reason: 'nothing moves when its button comes beside it');
  });

  testWidgets('a short message has its time beside it, a longer one under its last line, and none is wider than its room', (
    tester,
  ) async {
    const long = 'The key of the meeting room lies in the drawer beside the window, below the coffee cups';
    await _pump(tester, [_tile('Yes'), _tile(long)]);
    final times = find.text('9:15 AM');
    final short = tester.getRect(find.text('Yes')), words = tester.getRect(find.text(long));
    expect(tester.getRect(times.first).left, greaterThan(short.right));
    expect(tester.getRect(times.last).top, greaterThanOrEqualTo(words.bottom));
    expect(tester.getSize(find.ancestor(of: find.text(long), matching: find.byType(TileShape))).width, 300);
  });

  test('a message takes four fifths of a narrow line and never more than a line is read in', () {
    expect(MessageTile.widestIn(390), 312);
    expect(MessageTile.widestIn(4000), MessageTile.widestIn(5000));
  });

  test('what the same person writes within five minutes belongs together', () {
    final nine = DateTime(2026, 5, 14, 9);
    bool follows(String author, Duration later) =>
        followsMessage(author: author, at: nine.add(later), before: 'ana', beforeAt: nine);
    expect(follows('ana', const Duration(minutes: 4)), isTrue);
    expect(follows('ana', const Duration(minutes: 5)), isFalse);
    expect(follows('bo', Duration.zero), isFalse);
  });
}
