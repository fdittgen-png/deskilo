// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4788 -- the installation console's caller address: the stored header is chosen, the operator changes it with the
// second factor, nothing moves without it, and a server before 1151 says it does not state one.
import 'package:deskilo/core/demo/data/mcp_onboarding_repository.dart';
import 'package:deskilo/features/mcp/domain/mcp_onboarding.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_caller_address_section.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Future<List<String>> _pump(
  WidgetTester tester,
  FakeMcpOnboardingRepository onboarding, {
  bool enabled = true,
}) async {
  final changes = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(mcpOnboarding: onboarding),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: InstanceCallerAddressSection(
            enabled: enabled,
            change: (message, action) async {
              changes.add(message);
              await action();
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

SegmentedButton<CallerAddressHeader> _choice(WidgetTester tester) =>
    tester.widget(find.byType(SegmentedButton<CallerAddressHeader>));

void main() {
  testWidgets('the stored header is chosen, and the operator states another', (
    tester,
  ) async {
    final onboarding = FakeMcpOnboardingRepository();
    final changes = await _pump(tester, onboarding);
    expect(_choice(tester).selected, {CallerAddressHeader.cloudflare});

    await tester.tap(
      find.byKey(const ValueKey('instance-caller-header-ownProxy')),
    );
    await tester.pumpAndSettle();
    expect(
      onboarding.calls,
      contains('setCallerAddressHeader:x-forwarded-for'),
    );
    expect(changes, hasLength(1));
    expect(_choice(tester).selected, {
      CallerAddressHeader.ownProxy,
    }, reason: 'read again from the server');
  });

  testWidgets('without the second factor nothing moves', (tester) async {
    final onboarding = FakeMcpOnboardingRepository();
    await _pump(tester, onboarding, enabled: false);
    expect(_choice(tester).onSelectionChanged, isNull);
    await tester.tap(find.byKey(const ValueKey('instance-caller-header-none')));
    await tester.pumpAndSettle();
    expect(
      onboarding.calls,
      isNot(contains(startsWith('setCallerAddressHeader'))),
    );
  });

  testWidgets('a server before 1151 says it does not state one', (
    tester,
  ) async {
    await _pump(tester, FakeMcpOnboardingRepository()..callerHeader = null);
    expect(
      find.byKey(const ValueKey('instance-caller-header-unknown')),
      findsOneWidget,
    );
    expect(find.byType(SegmentedButton<CallerAddressHeader>), findsNothing);
  });

  test('the wire values are the server\'s', () {
    expect(
      [for (final h in CallerAddressHeader.values) h.wire],
      ['cf-connecting-ip', 'x-forwarded-for', 'none'],
    );
    expect(CallerAddressHeader.fromWire('something else'), isNull);
  });
}
