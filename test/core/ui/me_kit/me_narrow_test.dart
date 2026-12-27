// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me is narrowed by (docs/design/ME_DESIGN_LANGUAGE.md §4): its views, and the businesses, always in one
// order and in their own colours. What is chosen is in sight, and what a person has just tapped stays where it is.
import 'package:deskilo/core/ui/me_kit/me_narrow.dart';
import 'package:deskilo/core/ui/me_kit/me_source_chip.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_host.dart';

/// A choice among four views with long names, which keeps what is chosen.
class _Views extends StatefulWidget {
  const _Views({this.end = const {}, this.apart = false});

  /// The views that have something at the end of their line.
  final Set<int> end;
  final bool apart;

  @override
  State<_Views> createState() => _ViewsState();
}

class _ViewsState extends State<_Views> {
  int _chosen = 0;

  static const _names = ['Outstanding', 'Reservations', 'Personal information', 'Reminders sent to me'];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        MeNarrowing(
          apart: widget.apart,
          end: widget.end.contains(_chosen) ? const [SizedBox(width: 48, height: 48)] : const [],
          choice: MeChoice<int>(
            views: [for (final (i, name) in _names.indexed) (value: i, label: name, key: ValueKey('view-$i'))],
            chosen: _chosen,
            onChosen: (now) => setState(() => _chosen = now),
          ),
          line: const MeChipLine(label: 'line', chips: [Text('the line')]),
        ),
        Text('shows $_chosen'),
      ],
    ),
  );
}

Widget _businesses(Map<String, String> names, {String? chosen, Set<String> tests = const {}, List<String?>? log}) => Scaffold(
  body: MeBusinessLine(keys: 'biz', businesses: names, chosen: chosen, tests: tests, onChosen: (id) => log?.add(id)),
);

List<MeSourceChip> _chips(WidgetTester tester) => tester.widgetList<MeSourceChip>(find.byType(MeSourceChip)).toList();

void main() {
  // the letters of a test are as wide as they are high, so the views need more room here than on a screen
  testWidgets('the views stand side by side where they have room, and one tap changes them', (tester) async {
    await pumpInMe(tester, width: 2800, const _Views());
    expect(find.byKey(const ValueKey('me-choice-menu')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('view-2')));
    await tester.pumpAndSettle();
    expect(find.text('shows 2'), findsOneWidget);
  });

  testWidgets('where they have none, the chosen one says itself and has the others behind it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, const _Views());
    final button = find.byKey(const ValueKey('me-choice-menu'));
    expect(find.descendant(of: button, matching: find.text('Outstanding')), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.byKey(const ValueKey('view-0'))), isSemantics(isChecked: true));
    expect(tester.getSemantics(find.byKey(const ValueKey('view-3'))), isSemantics(isChecked: false));
    await tester.tap(find.byKey(const ValueKey('view-3')));
    await tester.pumpAndSettle();
    expect(find.text('shows 3'), findsOneWidget);
    expect(find.descendant(of: button, matching: find.text('Reminders sent to me')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('what stands at the end of the views goes under them where both have no room, and nothing is squeezed', (
    tester,
  ) async {
    Future<(Rect, Rect)> at(double width, {double textScale = 1}) async {
      await pumpInMe(
        tester,
        width: width,
        textScale: textScale,
        Scaffold(
          body: MeNarrowing(
            choice: MeChoice<int>(
              views: const [
                (value: 0, label: 'Invoices', key: ValueKey('view-0')),
                (value: 1, label: 'Information about me', key: ValueKey('view-1')),
              ],
              chosen: 0,
              onChosen: (_) {},
            ),
            end: [
              for (final (key, wide) in [('says most', 200.0), ('takes least', 120.0)])
                SizedBox(key: ValueKey(key), width: wide, height: 48),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: 'at $width');
      final end = find.byKey(ValueKey(width >= 1000 ? 'says most' : 'takes least'));
      return (tester.getRect(find.text('Invoices')), tester.getRect(end));
    }

    final (wide, wideEnd) = await at(1200);
    expect(find.byKey(const ValueKey('me-choice-menu')), findsNothing);
    expect(wideEnd.center.dy, closeTo(wide.center.dy, 1));
    final (phone, phoneEnd) = await at(390);
    expect(find.byKey(const ValueKey('me-choice-menu')), findsOneWidget);
    expect(phoneEnd.center.dy, closeTo(phone.center.dy, 1), reason: 'beside each other, the views in one button');
    final (large, largeEnd) = await at(390, textScale: 2);
    expect(largeEnd.top, greaterThan(large.bottom), reason: 'under each other');
    expect(large.width, greaterThan(phone.width * 1.9), reason: 'its words are whole');
  });

  testWidgets('the views and the line under them stay where they are, whether a view has something at its end or not', (
    tester,
  ) async {
    await pumpInMe(tester, width: 2000, const _Views(apart: true, end: {1}));
    Offset views() => tester.getTopLeft(find.byType(SegmentedButton<int>));
    Offset line() => tester.getTopLeft(find.text('the line'));
    final before = (views(), line());
    await tester.tap(find.byKey(const ValueKey('view-1')));
    await tester.pumpAndSettle();
    expect((views(), line()), before);
    expect(line().dy, greaterThan(views().dy), reason: 'under the views, at the desk too');
  });

  testWidgets('businesses: all of them first, then by name whatever their case or accents, each in its own colour', (
    tester,
  ) async {
    final log = <String?>[];
    await pumpInMe(
      tester,
      width: 1440,
      _businesses(const {'w3': 'studio Lotus', 'w1': 'Étage 4', 'w2': 'Fabrique', 'w4': 'Atelier'}, chosen: 'w2', log: log),
    );
    final chips = _chips(tester);
    expect(chips.map((chip) => chip.label).skip(1), ['Atelier', 'Étage 4', 'Fabrique', 'studio Lotus']);
    expect(chips.first.hue, isNull);
    expect(chips[1].hue, MeTokens.light.sourceHueOf('w4'));
    expect(chips.where((chip) => chip.selected).single.label, 'Fabrique');
    await tester.tap(find.byKey(const ValueKey('biz-w4')));
    await tester.tap(find.byKey(const ValueKey('biz-all')));
    expect(log, ['w4', null]);
  });

  testWidgets('a business named with its installation has the colour it has everywhere', (tester) async {
    await pumpInMe(tester, width: 1440, _businesses(const {'inst-b:w1': 'Leipzig'}));
    expect(_chips(tester).last.hue, MeTokens.light.sourceHueOf('w1'));
  });

  testWidgets('a business of test data says so and wears no colour of a business', (tester) async {
    await pumpInMe(tester, width: 1440, _businesses(const {'w1': 'Atelier', 'w2': 'Trial'}, tests: {'w2'}));
    final trial = _chips(tester).last;
    expect(trial.label, 'Trial · Test');
    expect(trial.hue, isNull);
    expect(trial.icon, Icons.science_outlined);
  });

  testWidgets('the chosen business is in sight, however many stand before it', (tester) async {
    final names = {for (var i = 10; i < 30; i++) 'w$i': 'Business $i'};
    await pumpInMe(tester, _businesses(names, chosen: 'w27'));
    final chosen = tester.getRect(find.byKey(const ValueKey('biz-w27')));
    expect(chosen.left, greaterThanOrEqualTo(0));
    expect(chosen.right, lessThanOrEqualTo(390));
  });

  testWidgets('bringing the chosen chip into sight moves its own line and never the page', (tester) async {
    final names = {for (var i = 10; i < 30; i++) 'w$i': 'Business $i'}, page = ScrollController();
    addTearDown(page.dispose);
    var chosen = 'w10';
    late StateSetter choose;
    await pumpInMe(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          controller: page,
          child: Column(
            children: [
              const SizedBox(height: 600),
              StatefulBuilder(
                builder: (context, setState) {
                  choose = setState;
                  return MeBusinessLine(keys: 'biz', businesses: names, chosen: chosen, onChosen: (_) {});
                },
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    expect(page.offset, 0);
    choose(() => chosen = 'w28');
    await tester.pumpAndSettle();
    expect(page.offset, 0);
    expect(tester.getRect(find.byKey(const ValueKey('biz-w28'))).right, lessThanOrEqualTo(390));
  });
}
