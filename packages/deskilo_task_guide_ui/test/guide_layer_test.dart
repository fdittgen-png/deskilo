// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What lies over the app while a guide runs: the circle stays on the layer,
// its menu opens to the side that has room, and the ring comes to rest - at
// once when motion is off.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invented_words.dart';

const _layer = Size(400, 600);

Finder _key(String name) => find.byKey(ValueKey('guide-host-$name'));

/// Lays [child] over a layer of the size [_layer].
Future<void> _over(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(size: _layer, child: child),
    ),
  ),
);

void main() {
  testWidgets('the circle stays on the layer however far it is dragged', (
    tester,
  ) async {
    var at = const Offset(300, 500);
    var taps = 0;
    await _over(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Stack(
          children: [
            GuideBubble(
              words: const InventedWords(),
              position: at,
              bounds: _layer,
              current: 2,
              total: 5,
              onMove: (p) => setState(() => at = p),
              onTap: () => taps++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('2/5'), findsOneWidget);
    expect(find.bySemanticsLabel('w-restore 2/5'), findsOneWidget);
    await tester.drag(_key('bubble'), const Offset(900, 900));
    await tester.pump();
    expect(
      tester.getRect(_key('bubble')).bottomRight,
      _layer.bottomRight(Offset.zero),
    );
    await tester.drag(_key('bubble'), const Offset(-900, -900));
    await tester.pump();
    expect(tester.getTopLeft(_key('bubble')), Offset.zero);
    await tester.tap(_key('bubble'));
    expect(taps, 1);

    // A circle kept from a larger window is brought back.
    expect(
      GuideBubble.clampTo(const Offset(2000, -5), _layer),
      const Offset(400 - guideBubbleSize, 0),
    );
  });

  testWidgets('the menu opens to the free side and closes before it acts', (
    tester,
  ) async {
    final told = <String>[];
    Future<void> openAt(Offset bubble) => _over(
      tester,
      GuideBubbleMenu(
        bubble: bubble,
        bounds: _layer,
        actions: [
          GuideBubbleAction(
            id: 'done',
            icon: Icons.check,
            label: 'w-done',
            perform: () => told.add('done'),
          ),
        ],
        onDismiss: () => told.add('closed'),
      ),
    );

    await openAt(const Offset(340, 500));
    expect(tester.getRect(_key('menu')).bottom, lessThanOrEqualTo(500));
    expect(tester.getRect(_key('menu')).right, lessThanOrEqualTo(400));
    await openAt(const Offset(0, 20));
    expect(
      tester.getRect(_key('menu')).top,
      greaterThanOrEqualTo(20 + guideBubbleSize),
    );
    expect(tester.getRect(_key('menu')).left, greaterThanOrEqualTo(0));

    await tester.tap(_key('menu-done'));
    expect(told, ['closed', 'done']);
    told.clear();
    await tester.tapAt(const Offset(390, 590));
    expect(told, ['closed']);
  });

  testWidgets('the ring flashes, pulses and comes to rest', (tester) async {
    const target = Rect.fromLTWH(100, 200, 80, 40);
    await _over(
      tester,
      const GuideAttention(target: target, bounds: _layer, motion: true),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(_key('flash'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(_key('flash'), findsNothing);
    expect(tester.getRect(_key('ring')), target.inflate(6));
  });

  testWidgets('the ring rests at once when motion is off', (tester) async {
    const target = Rect.fromLTWH(100, 200, 80, 40);
    await _over(
      tester,
      const GuideAttention(target: target, bounds: _layer, motion: false),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_key('flash'), findsNothing);
    expect(tester.getRect(_key('ring')), target.inflate(6));
    expect(tester.getRect(_key('pointer')).bottom, lessThan(target.top));
  });
}
