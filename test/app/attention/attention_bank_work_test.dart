// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: "Match N bank movements" on What needs you, tapped in the whole
// app, opens the page whose work adds up to that N, and one back returns to
// the list. Walked in the Demo's first business on a phone and at the desk.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_work_view.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// Lets the page read and draw; the app keeps timers of its own, so it never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the task opens its own movements and is returned to (${size.width.toInt()})', (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: size);
      final keep = container.listen(attentionProvider, (_, _) {});
      addTearDown(keep.close);
      router.go(Routes.attention);
      await _settle(tester);
      final line = (await container.read(attentionProvider.future)).singleWhere(
        (l) => l.action == AttentionAction.matchBankLines,
      );
      final row = find.text('Match ${line.count} bank movements');
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
      // The scrolling stops once the line is built, which can be just below the edge of the window.
      await tester.ensureVisible(row);
      await tester.pump();
      await tester.tap(row);
      await _settle(tester);
      expect(find.byType(AttentionScreen), findsNothing);

      final workspaceId = container.read(currentWorkspaceProvider).value!.id;
      final all = await container.read(bankStatementsProvider(workspaceId).future);
      expect(all.toDoCount, line.count, reason: 'the page and the task count the same');
      expect(all.withWork.length, greaterThan(1), reason: 'the Demo has several statements with work');
      expect(find.byType(BankWorkView), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('bank-work-total'))).data,
        'Match ${line.count} bank movements',
      );

      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(AttentionScreen), findsOneWidget);
      expect(find.byType(BankWorkView), findsNothing);
    });
  }
}
