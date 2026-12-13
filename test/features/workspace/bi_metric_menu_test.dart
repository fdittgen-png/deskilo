// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 -- the figure a visual binds is a short choice: at the desk a
// menu under the button that asked (no sheet), on a phone the sheet keyed
// bi-metric-picker. Each line says what its figure is.
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/presentation/report_editor/bi_report_metric_picker.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart'
    show biModuleViews;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _modules = [
  for (final m in biModules)
    if (biModuleViews.containsKey(m.id)) m,
].take(2).toList();

/// A button that asks for a figure, and what it answered.
Future<List<String?>> _pumpButton(WidgetTester tester, Size size) async {
  final answers = <String?>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Builder(
            builder: (button) => TextButton(
              key: const ValueKey('figure'),
              onPressed: () async =>
                  answers.add(await pickBiMetric(button, _modules)),
              child: const Text('Change'),
            ),
          ),
        ),
      ),
    ),
    size: size,
  );
  return answers;
}

void main() {
  test('the registry offers two figures to choose from', () {
    expect(_modules, hasLength(2));
  });

  testWidgets('at 1440 the figures open as a menu under the button, each '
      'with its facts; no sheet', (tester) async {
    final answers = await _pumpButton(tester, const Size(1440, 900));
    final button = find.byKey(const ValueKey('figure'));
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byKey(const ValueKey('bi-metric-picker')), findsNothing);
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNWidgets(2));
    final first = find.byKey(ValueKey('bi-metric-${_modules.first.id}'));
    expect(tester.getRect(first).top, greaterThanOrEqualTo(tester.getRect(button).bottom - 1));
    await tester.tap(find.byKey(ValueKey('bi-metric-${_modules.last.id}')));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNothing);
    expect(answers, [_modules.last.id]);
  });

  testWidgets('at 390 the figures open as the sheet', (tester) async {
    final answers = await _pumpButton(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('figure')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byKey(const ValueKey('bi-metric-picker')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('bi-metric-${_modules.first.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(answers, [_modules.first.id]);
  });
}
