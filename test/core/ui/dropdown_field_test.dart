// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the kit's choice fields keep their promises -- a field inside a
// Form shows its validator's problem under itself and validates once a value
// is chosen; the compact picker answers a new choice once, never the current
// one again, names itself for a screen reader and is disabled without a
// handler.
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('a compact picker is as wide as its longest choice, and no wider than its room', (tester) async {
    Future<double> widthIn(double room) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: room,
            child: Align(
              child: AppCompactDropdown<int>(
                value: 0,
                items: const [(0, 'All'), (1, 'Every kind of order there is')],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: '$room');
      return tester.getSize(find.byType(DropdownButton<int>)).width;
    }

    final whole = await widthIn(700);
    expect(whole, lessThan(600));
    expect(await widthIn(200), 200);
  });

  testWidgets('a choice without a text is refused in development', (tester) async {
    await tester.pumpWidget(
      _host(AppDropdownField<String>(label: 'Customer', items: const [('a', 'Ada'), ('b', ' ')], onChanged: (_) {})),
    );
    expect(tester.takeException(), isAssertionError);
  });

  testWidgets('a field in a Form shows its validator problem until a value is chosen', (tester) async {
    final form = GlobalKey<FormState>();
    String? chosen;
    await tester.pumpWidget(
      _host(
        Form(
          key: form,
          child: StatefulBuilder(
            builder: (context, setState) => AppDropdownField<String>(
              key: const ValueKey('pick'),
              label: 'Currency',
              value: chosen,
              items: const [('EUR', 'Euro'), ('CHF', 'Franc')],
              validator: (v) => v == null ? 'Required' : null,
              onChanged: (v) => setState(() => chosen = v),
            ),
          ),
        ),
      ),
    );

    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Franc').last);
    await tester.pumpAndSettle();

    expect(chosen, 'CHF');
    expect(form.currentState!.validate(), isTrue);
    await tester.pump();
    expect(find.text('Required'), findsNothing);
  });

  testWidgets('a heading stands over its choices in the menu, cannot be chosen, and is not in the closed field', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) => AppDropdownField<String>(
            key: const ValueKey('pick'),
            label: 'Pass',
            value: chosen,
            items: const [('a', 'Morning ten'), ('b', 'Evening ten'), ('c', 'French ten')],
            headingBefore: (v) => switch (v) {
              'a' => const Text('Yoga'),
              'c' => const Text('Languages'),
              _ => null,
            },
            onChanged: (v) => setState(() => chosen = v),
          ),
        ),
      ),
    );
    // the menu opens and closes with a motion each time
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final field = find.byKey(const ValueKey('pick'));
    await tap(field);
    expect(find.text('Yoga'), findsOneWidget);
    await tap(find.text('Languages'));
    expect(chosen, isNull);
    await tap(find.text('French ten').last);
    expect(chosen, 'c');
    expect(find.text('French ten').hitTestable(), findsOneWidget, reason: 'the closed field names the choice made');
    expect(find.text('Languages'), findsNothing);
    await tap(field);
    await tap(find.text('Evening ten').last);
    expect(chosen, 'b');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the compact picker answers a new choice once and never the current one', (tester) async {
    final answers = <int>[];
    await tester.pumpWidget(
      _host(
        AppCompactDropdown<int>(
          key: const ValueKey('hours'),
          value: 2,
          items: const [(1, 'one'), (2, 'two'), (3, 'three')],
          itemKey: (v) => ValueKey('hours-$v'),
          semanticLabel: 'Hours',
          onChanged: answers.add,
        ),
      ),
    );

    expect(find.bySemanticsLabel(RegExp('^Hours')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hours')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hours-2')).last);
    await tester.pumpAndSettle();
    expect(answers, isEmpty);

    await tester.tap(find.byKey(const ValueKey('hours')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hours-3')).last);
    await tester.pumpAndSettle();
    expect(answers, [3]);
  });

  testWidgets('the compact picker without a handler is disabled', (tester) async {
    await tester.pumpWidget(
      _host(
        const AppCompactDropdown<int>(
          key: ValueKey('off'),
          value: 1,
          items: [(1, 'one'), (2, 'two')],
          onChanged: null,
        ),
      ),
    );

    expect(tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>)).onChanged, isNull);
    await tester.tap(find.byKey(const ValueKey('off')));
    await tester.pumpAndSettle();
    expect(find.text('two'), findsNothing);
  });
}
