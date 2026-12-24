// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The browser hands an address (its Back and Forward, a link, a typed one) to
// the first router that is listened to. While the Demo is open that has to be
// the Demo's: the app behind it is not on the screen, and an address it takes
// changes nothing anybody sees.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_entry.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

/// A fixed number of frames: the Demo keeps timers and streams alive, so it
/// never settles by itself.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 15; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The browser shows [address] and tells the app, as it does after a press on
/// Back or Forward.
Future<void> _browserGoesTo(WidgetTester tester, String address) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': address, 'state': null}),
    ),
    (_) {},
  );
  await _settle(tester);
}

/// The path of the page the app in [container] has open.
String _pageOf(ProviderContainer container) =>
    container.read(routerProvider).state.uri.path;

void main() {
  testWidgets('Back and Forward turn the pages of the Demo while it is open, '
      'and those of the app after it', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(),
        child: const DeskiloRoot(),
      ),
    );
    await _settle(tester);
    final app = ProviderScope.containerOf(
      tester.element(find.byType(DeskiloRoot)),
    );
    app
        .read(routerProvider)
        .go('/demo?space=pezenas&persona=owner&to=/features');
    await _settle(tester);
    await tester.tap(find.byKey(const Key('demo-entry-start')));
    await _settle(tester);
    expect(app.read(demoEntryProvider), isTrue);
    final behind = _pageOf(app);

    final demo = ProviderScope.containerOf(
      tester.element(find.byType(FeaturesScreen)),
    );
    demo.read(routerProvider).go('/directory');
    await _settle(tester);
    expect(_pageOf(demo), '/directory');
    expect(find.byType(FeaturesScreen), findsNothing);

    await _browserGoesTo(tester, '/features');
    expect(_pageOf(demo), '/features');
    expect(find.byType(FeaturesScreen), findsOneWidget);
    await _browserGoesTo(tester, '/directory');
    expect(_pageOf(demo), '/directory');
    expect(find.byType(FeaturesScreen), findsNothing);
    expect(_pageOf(app), behind, reason: 'the app behind the Demo stays where it is');

    await tester.tap(find.byKey(DemoControls.leaveKey));
    await _settle(tester);
    expect(app.read(demoEntryProvider), isFalse);
    await _browserGoesTo(tester, '/features');
    expect(_pageOf(app), '/features');
    expect(find.byType(FeaturesScreen), findsOneWidget);
  });
}
