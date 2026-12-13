// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S9 -- Me's motion (ME_DESIGN_LANGUAGE.md §5.5): every token's duration is 0 under reduced motion, and a
// stream's first appearance staggers its first six items 30 ms apart, the seventh and later at once, and nothing under
// reduced motion. That no Me presentation file writes a duration of its own is me_tokens_test's.
import 'package:deskilo/features/me/presentation/kit/me_stagger.dart';
import 'package:deskilo/features/me/presentation/kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> _pump(
  WidgetTester tester, {
  required bool reduced,
  Widget? child,
}) async {
  late BuildContext at;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            at = context;
            return child ?? const SizedBox();
          },
        ),
      ),
    ),
  );
  return at;
}

double _opacity(WidgetTester tester, String key) => tester
    .widget<FadeTransition>(
      find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

Widget _stream(int count) => Column(
  children: [
    for (var i = 0; i < count; i++)
      MeStagger(key: ValueKey('item-$i'), index: i, child: Text('$i')),
  ],
);

void main() {
  testWidgets(
    'every motion token is 0 under reduced motion, and itself otherwise',
    (tester) async {
      for (final reduced in [false, true]) {
        final at = await _pump(tester, reduced: reduced);
        for (final (of, token) in [
          (MeMotion.tapOf, MeMotion.tap),
          (MeMotion.quickOf, MeMotion.quick),
          (MeMotion.standardOf, MeMotion.standard),
          (MeMotion.emphasisOf, MeMotion.emphasis),
          (MeMotion.celebrateOf, MeMotion.celebrate),
        ]) {
          expect(of(at), reduced ? Duration.zero : token);
        }
      }
    },
  );

  testWidgets(
    'a stream staggers its first six items, 30 ms apart, the seventh at once',
    (tester) async {
      await _pump(tester, reduced: false, child: _stream(7));
      expect(_opacity(tester, 'item-0'), 0);
      expect(
        _opacity(tester, 'item-6'),
        1,
        reason: 'past the sixth, an item is simply there',
      );
      // the first has fully arrived before the sixth has begun to
      await tester.pump(MeMotion.standard);
      expect(_opacity(tester, 'item-0'), 1);
      expect(_opacity(tester, 'item-5'), lessThan(1));
      await tester.pump(MeMotion.staggerStep * 5);
      expect(_opacity(tester, 'item-5'), 1);
    },
  );

  testWidgets('under reduced motion every item is there at once', (
    tester,
  ) async {
    await _pump(tester, reduced: true, child: _stream(3));
    for (var i = 0; i < 3; i++) {
      expect(_opacity(tester, 'item-$i'), 1);
    }
  });

  testWidgets('an item rebuilt does not appear again', (tester) async {
    await _pump(tester, reduced: false, child: _stream(2));
    await tester.pumpAndSettle();
    await _pump(tester, reduced: false, child: _stream(2));
    expect(_opacity(tester, 'item-1'), 1);
  });
}
