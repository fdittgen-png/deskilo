// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dialog a booking cap is picked in answers with one of three: a number, a reset, or nothing chosen.
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/features/workspace/presentation/member_admin/member_limit_picker.dart';
import 'package:deskilo/features/workspace/presentation/member_admin/member_limit_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  /// Opens the picker of a cap that takes presets alone, does [act] in it and hands back the answer.
  Future<MemberLimitPick> answerTo(WidgetTester tester, Future<void> Function() act) async {
    MemberLimitPick? answer;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answer = await pickMemberLimit(
            context,
            MemberLimitChoice(
              title: 'Cap',
              explanation: 'How many',
              helpAnchor: HelpAnchor.membersSimultaneous,
              resetLabel: 'Default',
              presets: const [1, 2],
              current: 2,
              resetKey: const ValueKey('reset'),
              presetKey: (preset) => ValueKey('preset-$preset'),
              cancelKey: const ValueKey('cancel'),
            ),
          ),
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing, reason: 'this cap takes no other number');
    await act();
    await tester.pumpAndSettle();
    return answer!;
  }

  testWidgets('a preset is a number', (tester) async {
    final answer = await answerTo(tester, () => tester.tap(find.byKey(const ValueKey('preset-1'))));
    expect(answer, isA<LimitNumber>().having((n) => n.value, 'value', 1));
  });

  testWidgets('the reset is no number', (tester) async {
    expect(await answerTo(tester, () => tester.tap(find.byKey(const ValueKey('reset')))), isA<LimitReset>());
  });

  testWidgets('cancel and a tap beside the dialog choose nothing', (tester) async {
    expect(await answerTo(tester, () => tester.tap(find.byKey(const ValueKey('cancel')))), isA<LimitCancelled>());
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await answerTo(tester, () => tester.tapAt(const Offset(5, 5))), isA<LimitCancelled>());
  });
}
