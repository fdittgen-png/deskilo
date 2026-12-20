// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wall tablet stays locked when its features change: the kiosk route holds one lock around whichever surface it
// shows, so moving between the plan, the plan with the door, the door alone and "nothing to check in to" while the
// tablet is up never releases the pin, and the "nothing" message is shown inside the lock too.
import 'package:deskilo/app/routes/kiosk_route.dart';
import 'package:deskilo/features/kiosk/presentation/widgets/kiosk_lock.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/kiosk_screen.dart' show pumpKiosk;

/// The features the test hands the kiosk route; changed while the tablet is up.
class _Terminal extends Notifier<Set<WorkspaceFeature>> {
  @override
  Set<WorkspaceFeature> build() => const {
    WorkspaceFeature.placeBooking,
    WorkspaceFeature.kioskMode,
  };

  /// Switches the business's features, as an owner would from another device.
  void show(Set<WorkspaceFeature> features) => state = features;
}

final _terminal = NotifierProvider<_Terminal, Set<WorkspaceFeature>>(
  _Terminal.new,
);

const _places = {WorkspaceFeature.placeBooking, WorkspaceFeature.kioskMode};
const _placesAndDoor = {..._places, WorkspaceFeature.sessions};
const _door = {WorkspaceFeature.sessions, WorkspaceFeature.kioskMode};
const _nothing = {WorkspaceFeature.kioskMode};

void main() {
  const pinChannel = MethodChannel('deskilo/kiosk');
  late List<String> pinCalls;

  setUp(() {
    pinCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pinChannel, (call) async {
          pinCalls.add(call.method);
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pinChannel, null);
  });

  testWidgets(
    'switching between the four surfaces while mounted pins once and never unpins',
    (tester) async {
      await pumpKiosk(
        tester,
        featureFlags: const {'placeBooking': true, 'sessions': true},
        extra: [
          enabledFeaturesSyncProvider.overrideWith(
            (ref) => ref.watch(_terminal),
          ),
        ],
      );
      expect(pinCalls, ['lock']);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(KioskRoute)),
      );
      for (final features in [
        _placesAndDoor,
        _door,
        _nothing,
        _places,
        _nothing,
        _placesAndDoor,
      ]) {
        container.read(_terminal.notifier).show(features);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          pinCalls,
          ['lock'],
          reason:
              'the lock is held across the change to ${kioskTerminalOf(features).name}',
        );
        expect(find.byType(KioskLock), findsOneWidget);
      }
    },
  );

  testWidgets('"nothing to check in to" is shown inside the lock', (
    tester,
  ) async {
    await pumpKiosk(
      tester,
      featureFlags: const {'placeBooking': false},
      extra: [
        enabledFeaturesSyncProvider.overrideWith(
          (ref) => const {WorkspaceFeature.kioskMode},
        ),
      ],
    );
    expect(find.byKey(const ValueKey('kiosk-nothing')), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('kiosk-nothing')),
        matching: find.byType(KioskLock),
      ),
      findsOneWidget,
    );
    expect(pinCalls, ['lock']);
  });
}
