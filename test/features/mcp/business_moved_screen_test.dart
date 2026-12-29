// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first page of a business that has moved: a member of the Demo's business meets it before anything else and goes on from it; a
// failed read is an error with a retry, never "not moved"; while the app is filmed the new server is an invented one.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/mcp/providers/business_moved_providers.dart';
import 'package:deskilo/features/me/presentation/me_data_tab.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Where the business is now: the made-up new server of the Demo.
final demoMovedAway = BusinessMoved(
  name: 'Nordlicht Server',
  address: 'https://new-server.example.com',
  country: 'DE',
  movedAt: DateTime.utc(2026, 12, 1, 10),
);

final _to = find.byKey(const ValueKey('business-moved-to'));

/// Shows the page alone, over a server that answers as [server] does.
Future<void> _open(WidgetTester tester, FakeBusinessMoveRepository server, {bool filmed = false, bool feature = true}) async {
  await pumpApp(tester, const BusinessMovedScreen(), size: const Size(390, 844), overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server),
    if (filmed) recordingPrivacyProvider.overrideWithValue(true),
    enabledFeaturesSyncProvider.overrideWithValue({if (feature) WorkspaceFeature.businessesOnOtherServers}),
  ]);
  await tester.pumpAndSettle();
}

void main() {
  test('the way to the own data is the address of that page', () {
    expect(meDataRoute(view: MeDataView.profile), Routes.meDataProfile);
  });

  test('an answer without a yes or a no is a failed read, and a no is "not moved"', () {
    expect(() => BusinessMoved.fromJson(jsonDecode('{}')), throwsFormatException);
    expect(BusinessMoved.fromJson(jsonDecode('{"moved": false}')), isNull);
  });

  testWidgets('a person of the Demo meets the page first, and goes on into the business from there', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // the Demo has clocks that never stand still
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await settle();
    final scope = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final router = scope.read(routerProvider)..go('/workspace-settings');
    await settle();
    expect(router.state.uri.path, '/workspace-settings', reason: 'a business that is here opens as always');

    (scope.read(businessMoveRepositoryProvider) as FakeBusinessMoveRepository).gone = demoMovedAway;
    scope.read(readMovedAgainProvider)(scope.read(currentWorkspaceProvider).value!.id);
    await settle();
    expect(router.state.uri.path, '/moved');
    expect(tester.widget<Text>(_to).data, allOf(contains('Nordlicht Server'), contains('https://new-server.example.com')));

    final look = find.byKey(const ValueKey('business-moved-look'));
    await tester.ensureVisible(look);
    await tester.tap(look);
    await settle();
    router.go('/workspace-settings');
    await settle();
    expect(router.state.uri.path, '/workspace-settings', reason: 'whoever looks into it is not sent back');
  });

  testWidgets('a server that does not say sends nobody to the page', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..unread = const FormatException('no answer'));
    final scope = ProviderScope.containerOf(tester.element(find.byType(BusinessMovedScreen)));
    expect(scope.read(movedFactProvider), MovedFact.unknown);
  });

  testWidgets('a failed read says so, and reads again', (tester) async {
    final server = FakeBusinessMoveRepository()
      ..gone = demoMovedAway
      ..unread = const FormatException('no answer');
    await _open(tester, server);
    expect(_to, findsNothing);
    server.unread = null;
    await tester.tap(find.byKey(const ValueKey('business-moved-retry')));
    await tester.pumpAndSettle();
    expect(_to, findsOneWidget);
  });

  testWidgets('the address is copied; the owner page is offered only while its function is on', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester, FakeBusinessMoveRepository()..gone = demoMovedAway, feature: false);
    await tester.tap(find.byKey(const ValueKey('business-moved-copy')));
    await tester.pumpAndSettle();
    expect(copied, ['https://new-server.example.com']);
    expect(find.byKey(const ValueKey('business-moved-data')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-moved-owner')), findsNothing);
  });

  testWidgets('while the app is filmed neither the name nor the address of the new server is shown', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..gone = demoMovedAway, filmed: true);
    expect(tester.widget<Text>(_to).data, isNot(anyOf(contains('Nordlicht'), contains('new-server.example.com'))));
    expect(find.byKey(const ValueKey('business-moved-owner')), findsOneWidget, reason: 'its owner, with the function on');
  });
}
