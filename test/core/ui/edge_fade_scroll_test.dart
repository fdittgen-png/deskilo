// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1184 — a chip row that scrolls has to say so.
//
// Four screens ended a filter row on a chip sliced in half by the
// screen edge. The rows did scroll; nothing said so, and a bisected
// chip reads as a rendering fault rather than as "there is more".
import 'package:deskilo/core/ui/edge_fade_scroll.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpRow(WidgetTester tester, int chips) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 300,
          child: EdgeFadeScroll(
            child: Row(
              children: [
                for (var i = 0; i < chips; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text('Filter number $i'),
                      onSelected: (_) {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _fade => find.byType(ShaderMask);

/// A strip of ten days of which one is chosen, 300 wide, with a mouse beside it, so that its arrows show.
Future<void> pumpDays(WidgetTester tester, {int chosen = 0, TextDirection direction = TextDirection.ltr}) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Directionality(
          textDirection: direction,
          child: Center(child: SizedBox(width: 300, child: _Days(chosen: chosen))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The days of [pumpDays]; a tap chooses one, as the strips of the app do.
class _Days extends StatefulWidget {
  const _Days({required this.chosen});

  final int chosen;

  @override
  State<_Days> createState() => _DaysState();
}

class _DaysState extends State<_Days> {
  late int _chosen = widget.chosen;

  @override
  Widget build(BuildContext context) => EdgeFadeScroll(
    child: Row(
      children: [
        for (var i = 0; i < 10; i++)
          ChoiceChip(
            key: ValueKey('day-$i'),
            label: Text('Day $i'),
            selected: i == _chosen,
            showCheckmark: false,
            onSelected: (_) => setState(() => _chosen = i),
          ),
      ],
    ),
  );
}

/// The first day whose chip lies partly under the arrow at [arrow].
int _dayUnder(WidgetTester tester, Rect arrow) => [
  for (var i = 0; i < 10; i++)
    if (tester.getRect(find.byKey(ValueKey('day-$i'))).overlaps(arrow)) i,
].first;

void main() {
  testWidgets('a row that fits is not faded — the fade is information, '
      'not decoration', (tester) async {
    await pumpRow(tester, 1);
    expect(_fade, findsNothing);
  });

  testWidgets('a row that overflows fades at the end it continues past',
      (tester) async {
    await pumpRow(tester, 8);
    expect(_fade, findsOneWidget,
        reason: 'the last chip was being bisected with nothing to say '
            'there was more');
  });

  testWidgets('a row brought to a place as it opens stays there when it '
      'begins to fade', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 40,
            child: EdgeFadeScroll(
              controller: controller,
              child: const SizedBox(width: 2000, height: 40),
            ),
          ),
        ),
      ),
    );
    expect(_fade, findsNothing);
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    expect(_fade, findsOneWidget);
    expect(controller.offset, 600);
  });

  testWidgets('scrolled to the end, the fade moves to the side there is '
      'still content on', (tester) async {
    await pumpRow(tester, 8);
    final scrollable = find.byType(Scrollable);
    await tester.drag(scrollable, const Offset(-2000, 0));
    await tester.pumpAndSettle();

    final controller = Scrollable.of(tester.element(find.byType(FilterChip)
        .first));
    expect(controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 1),
        reason: 'the drag really did reach the end');
    // Still faded — but now on the LEFT, where the content it scrolled
    // past is. A row with content on both sides fades both.
    expect(_fade, findsOneWidget);
  });

  testWidgets('a row scrolled in its first frame keeps that place when the '
      'fade begins', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.jumpTo(200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: EdgeFadeScroll(
              controller: controller,
              child: Row(
                children: [
                  for (var i = 0; i < 8; i++) SizedBox(width: 100, child: Text('Chip $i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_fade, findsOneWidget);
    expect(controller.offset, 200);
  });

  testWidgets('the row still scrolls and its chips still take a tap',
      (tester) async {
    var tapped = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: EdgeFadeScroll(
              child: Row(
                children: [
                  for (var i = 0; i < 8; i++)
                    FilterChip(
                      label: Text('Chip $i'),
                      onSelected: (_) => tapped = i,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // A ShaderMask paints; it must not eat pointers.
    await tester.tap(find.text('Chip 0'));
    expect(tapped, 0);
  });

  for (final direction in TextDirection.values) {
    testWidgets('a day chosen under an arrow moves clear of it, ${direction.name}', (tester) async {
      await pumpDays(tester, direction: direction);
      final forward = find.byKey(const ValueKey('edge-fade-forward')), back = find.byKey(const ValueKey('edge-fade-back'));
      final under = _dayUnder(tester, tester.getRect(forward));
      // the part of the chip beside the arrow takes the tap
      final chip = tester.getRect(find.byKey(ValueKey('day-$under'))), arrow = tester.getRect(forward);
      final free = direction == TextDirection.ltr ? (chip.left + arrow.left) / 2 : (chip.right + arrow.right) / 2;
      await tester.tapAt(Offset(free, chip.center.dy));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.byKey(ValueKey('day-$under'))).selected, isTrue);
      for (final arrow in [forward, back]) {
        expect(tester.getRect(arrow).overlaps(tester.getRect(find.byKey(ValueKey('day-$under')))), isFalse);
      }

      // and back: the day before it, by then under the other arrow
      final before = tester.getRect(find.byKey(ValueKey('day-${under - 1}')));
      Scrollable.of(tester.element(find.byKey(const ValueKey('day-0')))).position.jumpTo(
        (under - 1) * before.width + before.width / 4,
      );
      await tester.pumpAndSettle();
      final half = tester.getRect(find.byKey(ValueKey('day-${under - 1}')));
      await tester.tapAt(Offset(direction == TextDirection.ltr ? half.right - 6 : half.left + 6, half.center.dy));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.byKey(ValueKey('day-${under - 1}'))).selected, isTrue);
      expect(tester.getRect(back).overlaps(tester.getRect(find.byKey(ValueKey('day-${under - 1}')))), isFalse);
    });
  }

  testWidgets('a strip opens with its chosen day in sight, clear of both arrows', (tester) async {
    await pumpDays(tester, chosen: 6);
    final day = tester.getRect(find.byKey(const ValueKey('day-6')));
    for (final arrow in ['edge-fade-back', 'edge-fade-forward']) {
      expect(tester.getRect(find.byKey(ValueKey(arrow))).overlaps(day), isFalse, reason: arrow);
    }
    final strip = tester.getRect(find.byType(EdgeFadeScroll));
    expect(day.left >= strip.left && day.right <= strip.right, isTrue);
  });
}
