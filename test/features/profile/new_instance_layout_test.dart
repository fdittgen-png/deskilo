// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the new-instance wizard on the wizard's page standard: at the desk the steps are listed above the step,
// which keeps the form measure; on a phone the steps fold into one line; a refused token is said above the step and
// the next try clears it.
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/core/ui/adaptive/page_measures.dart';
import 'package:deskilo/features/profile/presentation/screens/new_instance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';
import '../../helpers/pump_app.dart';

Future<FakeSupabaseManagement> _open(WidgetTester tester, Size size) async {
  final api = FakeSupabaseManagement();
  await pumpApp(
    tester,
    NewInstanceScreen(onFinish: (BackendEndpoint _) async {}),
    size: size,
    overrides: [supabaseManagementFactoryProvider.overrideWithValue((_) => api)],
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('at the desk the steps are listed and the step keeps the form measure', (tester) async {
    await _open(tester, const Size(1440, 900));
    expect(find.byKey(const ValueKey('wizard-step-account')), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-step-done')), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-progress-overview')), findsNothing);
    final token = tester.getRect(find.byKey(const ValueKey('instance-token')));
    expect(token.width, lessThanOrEqualTo(kFormColumnWidth));
    expect(token.center.dx, moreOrLessEquals(720, epsilon: 1), reason: 'the step stands in the middle of the page');
  });

  testWidgets('on a phone the steps fold into one line and the step takes the width', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('wizard-progress-overview')), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('instance-token'))).width, greaterThan(300));
  });

  testWidgets('a refused token is said above the step; the next check clears it and offers the organisation',
      (tester) async {
    final api = await _open(tester, const Size(1440, 900));
    api.unauthorized = true;
    await tester.enterText(find.byKey(const ValueKey('instance-token')), 'sbp_bad');
    await tester.tap(find.byKey(const ValueKey('instance-check-token')));
    await tester.pumpAndSettle();
    final error = find.byKey(const ValueKey('instance-error'));
    expect(error, findsOneWidget);
    expect(tester.getRect(error).top, lessThan(tester.getRect(find.byKey(const ValueKey('instance-token'))).top));

    api.unauthorized = false;
    await tester.tap(find.byKey(const ValueKey('instance-check-token')));
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(find.byKey(const ValueKey('instance-org-org-1')), findsOneWidget);
  });
}
