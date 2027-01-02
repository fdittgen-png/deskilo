// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page adds under the identity form keeps the form's own gap to the box that shows the address on documents: the
// name of its first field stands on its border and would lie on the box.
import 'package:deskilo/core/theme/app_spacing.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/presentation/widgets/personal_info_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  for (final layout in PersonalInfoLayout.values) {
    testWidgets('the added part keeps the gap to the preview, ${layout.name}', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: PersonalInfoForm(
              initial: PersonalInfo.empty,
              layout: layout,
              onSave: (_) async {},
              extraSection: const SizedBox(key: ValueKey('added'), height: 20),
            ),
          ),
        ),
        size: const Size(1200, 1000),
        overrides: standardTestOverrides(),
      );
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const ValueKey('personal-info-preview')));
      final added = tester.getRect(find.byKey(const ValueKey('added')));
      expect(added.top - box.bottom, greaterThanOrEqualTo(AppSpacing.md));
    });
  }
}
