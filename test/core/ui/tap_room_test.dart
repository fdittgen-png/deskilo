// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A small control inside a line of text takes the room of its words and is reached like any other: within 48 px, by a finger
// and by a screen reader. What the line itself opens is still opened by a tap on its own words.
import 'package:deskilo/core/ui/tap_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> done;

  Widget small(String name) => TapRoom(
    child: InkWell(key: ValueKey(name), onTap: () => done.add(name), child: SizedBox(width: 40, height: 16, child: Text(name))),
  );

  /// Two lines of words, each with a small control at its end, on a ground that opens something.
  Future<void> pump(WidgetTester tester, {double apart = 0}) async {
    done = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(60),
              child: TapField(
                child: InkWell(
                  onTap: () => done.add('ground'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: apart,
                    children: [
                      for (final name in ['a', 'b'])
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [const SizedBox(width: 200, height: 16), small(name)],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('it takes no more room than its words, and is reached beside them', (tester) async {
    await pump(tester, apart: 80);
    final a = tester.getRect(find.byKey(const ValueKey('a')));
    expect(a.size, const Size(40, 16));
    await tester.tapAt(a.center);
    await tester.tapAt(a.centerLeft - const Offset(3, 0));
    await tester.tapAt(a.bottomCenter + const Offset(0, 15));
    expect(done, ['a', 'a', 'a']);
    await tester.tapAt(a.centerLeft - const Offset(30, 0));
    expect(done.last, 'ground', reason: 'the words of the line open what the line is about');
  });

  testWidgets('of two close to each other the one that is tapped answers, and between them the nearer one', (
    tester,
  ) async {
    await pump(tester, apart: 12);
    final a = tester.getRect(find.byKey(const ValueKey('a'))), b = tester.getRect(find.byKey(const ValueKey('b')));
    await tester.tapAt(a.center);
    await tester.tapAt(b.center);
    await tester.tapAt(a.bottomCenter + const Offset(0, 3));
    await tester.tapAt(b.topCenter - const Offset(0, 3));
    expect(done, ['a', 'b', 'a', 'b']);
  });

  testWidgets('a screen reader has the whole target', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, apart: 80);
    final node = tester.getSemantics(find.byKey(const ValueKey('a')));
    expect(node.rect.size.width, greaterThanOrEqualTo(48));
    expect(node.rect.size.height, greaterThanOrEqualTo(48));
    expect(node, isSemantics(hasTapAction: true, label: 'a'));
    semantics.dispose();
  });

  testWidgets('a control that is gone is reached no more', (tester) async {
    await pump(tester, apart: 80);
    final a = tester.getRect(find.byKey(const ValueKey('a')));
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(60),
              child: TapField(
                child: InkWell(onTap: () => done.add('ground'), child: const SizedBox(width: 240, height: 112)),
              ),
            ),
          ),
        ),
      ),
    );
    done.clear();
    await tester.tapAt(a.center);
    expect(done, ['ground']);
  });
}
