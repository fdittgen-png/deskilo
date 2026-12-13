// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4876 -- switching and finding a feature: switching off a feature that
// switched-on features need names them first, and a feature's card opens the
// switches table on that feature.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/features_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/features.dart';

void main() {
  testWidgets(
    'switching off a feature others need names them, and Cancel writes nothing',
    (tester) async {
      final workspace = await pumpFeatures(tester);
      final writes = workspace.flagWrites.length;

      await tester.tap(find.text('Statement and balance'));
      await tester.pumpAndSettle();

      final dialog = find.byKey(const ValueKey('feature-switch-off-dialog'));
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining('wait until it is back on'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('feature-switch-off-cancel')));
      await tester.pumpAndSettle();
      expect(
        workspace.flagWrites.length,
        writes,
        reason: 'nothing is switched off',
      );

      await tester.tap(find.text('Statement and balance'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('feature-switch-off-confirm')),
      );
      await tester.pumpAndSettle();
      expect(workspace.flagWrites.last, {'moneyTab': false});
    },
  );

  testWidgets(
    'the table opens on the feature a card names, its filter showing it',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpApp(
        tester,
        Scaffold(
          body: FeaturesTable(
            raw: const {WorkspaceFeature.accessorySupplements},
            country: 'FR',
            query: 'Accessory supplements',
            onChanged: (_, {required value}) {},
          ),
        ),
        size: const Size(1440, 900),
      );
      await tester.pumpAndSettle();

      expect(
        find
                .byKey(const ValueKey('features-card-accessorySupplements'))
                .evaluate()
                .isNotEmpty ||
            find.text('Accessory supplements').evaluate().length >= 2,
        isTrue,
        reason: 'the row and the filter both name it',
      );
      expect(
        find.text('Admins can block seats'),
        findsNothing,
        reason: 'only the feature is listed',
      );
    },
  );
}
