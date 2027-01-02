// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sign-in page: its fields are of one height, the line over the services is as long on both sides of its words, and
// it is drawn only where a service is offered.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/auth/domain/social_provider.dart';
import 'package:deskilo/features/auth/presentation/widgets/auth_form_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// The sign-in page of a server that offers [services], in a window [width] wide.
Future<void> _open(WidgetTester tester, double width, List<SocialProvider> services) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository()..enabledSocialProviders = services;
  await tester.pumpWidget(
    ProviderScope(overrides: [...standardTestOverrides(auth: auth), newMe()], child: const DeskiloApp()),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('no service: no line announces one', (tester) async {
    await _open(tester, 800, const []);
    expect(find.byKey(const ValueKey('auth-password')), findsOneWidget);
    expect(find.text('or continue with'), findsNothing);
  });

  for (final width in const <double>[390, 1440]) {
    testWidgets('the line is as long on both sides and ends with the fields at $width px', (tester) async {
      await _open(tester, width, const [SocialProvider.google]);
      final form = tester.getRect(find.byKey(const ValueKey('auth-password')));
      final words = tester.getRect(find.text('or continue with'));
      final lines = find.descendant(of: find.byType(AuthSocialSection), matching: find.byType(Divider));
      final left = tester.getRect(lines.first);
      final right = tester.getRect(lines.last);
      expect(left.left, form.left);
      expect(right.right, form.right);
      expect(left.width, closeTo(right.width, 1));
      expect(words.left - left.right, closeTo(right.left - words.right, 1));
    });

    testWidgets('the address and the password are written in fields of one height at $width px', (tester) async {
      await _open(tester, width, const []);
      final heights = {
        for (final field in find.byType(AppTextField).evaluate()) field.size!.height,
      };
      expect(heights, hasLength(1));
      expect(heights.single, greaterThanOrEqualTo(44));
    }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.macOS}));
  }
}
