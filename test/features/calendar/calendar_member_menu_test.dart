// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 -- whose calendar is a short choice: at the desk a menu under
// the member chip (no sheet), on a phone the sheet. The same lines, with the
// same keys, either way.
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub/calendar_member_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _names = {'member-1': 'Flo', 'member-2': 'Ada', 'member-3': 'Zoé'};

/// A chip that asks whose calendar, and what it answered.
Future<List<String?>> _pumpChip(WidgetTester tester, Size size) async {
  final answers = <String?>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Builder(
            builder: (chip) => ActionChip(
              key: const ValueKey('calendar-member-chip'),
              label: const Text('Me'),
              onPressed: () async =>
                  answers.add(await pickCalendarMember(chip, _names, 'member-1')),
            ),
          ),
        ),
      ),
    ),
    overrides: standardTestOverrides(),
    size: size,
  );
  return answers;
}

void main() {
  testWidgets('at 1440 whose calendar opens as a menu under the chip: me '
      'first, then the others by name, no sheet', (tester) async {
    final answers = await _pumpChip(tester, const Size(1440, 900));
    final chip = find.byKey(const ValueKey('calendar-member-chip'));
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNWidgets(3));
    final me = find.byKey(const ValueKey('calendar-member-me'));
    final ada = find.byKey(const ValueKey('calendar-member-member-2'));
    expect(find.byKey(const ValueKey('calendar-member-member-1')), findsNothing);
    expect(tester.getRect(me).top, greaterThanOrEqualTo(tester.getRect(chip).bottom - 1));
    expect(tester.getRect(me).top, lessThan(tester.getRect(ada).top));

    await tester.tap(ada);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNothing);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(me);
    await tester.pumpAndSettle();
    expect(answers, ['member-2', 'member-1']);
  });

  testWidgets('at 390 whose calendar opens as the sheet, with the same lines', (
    tester,
  ) async {
    final answers = await _pumpChip(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('calendar-member-chip')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNothing);
    expect(find.byKey(const ValueKey('calendar-member-me')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-member-member-3')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(answers, ['member-3']);
  });
}
