// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A notice never covers the bar it reports on: a bar at the end of a page says how high it is for as long as it is there,
// and a notice stands above it (#4646), whether the bar fills the width or floats.
import 'package:deskilo/core/trace/refusal_action.dart';
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/let_go.dart';
import 'me_kit/me_host.dart';

Widget _page({required double? bar}) => Scaffold(
  body: Stack(
    children: [
      Center(
        child: Builder(
          builder: (context) =>
              TextButton(onPressed: () => AppSnack.success(context, 'paid'), child: const Text('pay')),
        ),
      ),
      Align(
        alignment: Alignment.topRight,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => AppSnack.error(context, 'refused', wayOut: RefusalAction.run('Enter the number', () {})),
            child: const Text('refuse'),
          ),
        ),
      ),
      if (bar != null)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: NoticesRiseAbove(child: SizedBox(key: const ValueKey('bar'), height: bar)),
        ),
    ],
  ),
);

/// A page whose bar comes in when something on it is chosen.
class _Choosing extends StatefulWidget {
  const _Choosing();

  @override
  State<_Choosing> createState() => _ChoosingState();
}

class _ChoosingState extends State<_Choosing> {
  bool _chosen = false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      _page(bar: _chosen ? 120 : null),
      TextButton(onPressed: () => setState(() => _chosen = true), child: const Text('choose')),
    ],
  );
}

void main() {
  testWidgets('a notice that stands there already moves up when a bar comes in, and closes by itself as ever', (
    tester,
  ) async {
    await pumpInMe(tester, const _Choosing());
    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('paid')).top, greaterThan(800 - 120));
    await tester.tap(find.text('choose'));
    await tester.pumpAndSettle();
    expect(find.text('paid'), findsOneWidget);
    expect(tester.getRect(find.text('paid')).bottom, lessThan(tester.getRect(find.byKey(const ValueKey('bar'))).top));
    await tester.pump(AppDurations.notice);
    await tester.pumpAndSettle();
    expect(find.text('paid'), findsNothing);
  });

  testWidgets('a notice on the screen is not lost when memory is cleaned up: it moves up and closes on a press', (
    tester,
  ) async {
    await pumpInMe(tester, const _Choosing());
    await tester.tap(find.text('refuse'));
    await tester.pumpAndSettle();
    await tester.runAsync(throwAwayWhatNobodyHolds);
    await tester.tap(find.text('choose'));
    await tester.pumpAndSettle();
    expect(find.text('refused'), findsOneWidget);
    expect(tester.getRect(find.text('refused')).bottom, lessThan(tester.getRect(find.byKey(const ValueKey('bar'))).top));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('refused'), findsNothing);
  });

  testWidgets('a notice stands above a floating bar, and at the foot of the page once the bar has gone', (
    tester,
  ) async {
    await pumpInMe(tester, _page(bar: 120));
    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('paid')).bottom, lessThan(tester.getRect(find.byKey(const ValueKey('bar'))).top));
    await tester.pumpWidget(const SizedBox());
    expect(BottomActionBarInset.height.value, 0);
    await pumpInMe(tester, _page(bar: null));
    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('paid')).top, greaterThan(800 - 120));
  });
}
