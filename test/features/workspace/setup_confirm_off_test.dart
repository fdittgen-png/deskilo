// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before features are switched off: only the button that says so is a yes.
import 'package:deskilo/features/workspace/presentation/widgets/setup_confirm_off.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('only Apply switches off; Cancel and closing the question do not', (tester) async {
    final said = <bool>[];
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => said.add(await confirmSetupSwitchOff(context)),
          child: const Text('ask'),
        ),
      ),
    );
    for (final answer in [
      () => tester.tap(find.byKey(const ValueKey('setup-levels-confirm-off-yes'))),
      () => tester.tap(find.byKey(const ValueKey('setup-levels-confirm-off-no'))),
      () => tester.tapAt(const Offset(5, 5)),
    ]) {
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      await answer();
      await tester.pumpAndSettle();
    }
    expect(said, [true, false, false]);
  });
}
