// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- Boards on this device, on a phone and at a desk, says in words what each port is and why one could not be
// used, and the boards it looks for again. The invariant: a port reads as the board's flash bridge, its own USB or of
// unknown kind; a port another program holds says so; a known board plugged in without its driver is named; a board
// that went away is shown with the tries so far, then as not found once the search ended, and Forget stops it. The
// search limits are edited in the Waits sheet in their own group: a longest pause shorter than the first is refused
// under its field and nothing is kept, a valid set is kept on this device.
import 'dart:async';

import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/board_usb_ids.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_port_info.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:deskilo/features/money/presentation/widgets/pairing_waits_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/usb_boards_panel.dart';
import 'package:deskilo/features/money/providers/usb_link_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _flash = '/dev/cu.usbserial-110', _own = '/dev/cu.usbmodem1201', _odd = '/dev/cu.usbserial-9', _held = 'COM7';

/// A host whose ports, their kinds and refusals, and the boards it looks for are as the test sets them.
class _Host extends UsbLinkHost {
  _Host() : super(ports: null, connect: null, installationHost: () => 'ref.supabase.co');

  final forgotten = <String>[];
  final _sought = <String, UsbLinkSought>{
    'board-away': const UsbLinkSought(_own, tries: 3, gaveUp: false),
    'board-lost': const UsbLinkSought(_flash, tries: 12, gaveUp: true),
  };

  @override
  bool get available => true;

  @override
  List<String> ports() => const [_flash, _own, _odd, _held];

  @override
  List<UsbPortInfo> describe() => [
    UsbPortInfo(path: _flash, vendorId: 0x1a86, productId: 0x7523, boards: boardUsbMatches(0x1a86, 0x7523)),
    UsbPortInfo(path: _own, vendorId: 0x303a, productId: 0x1001, boards: boardUsbMatches(0x303a, 0x1001)),
    const UsbPortInfo(path: _odd),
    const UsbPortInfo(path: _held),
    const UsbPortInfo(
      boards: [(profile: BoardProfile.e32r40t, role: BoardUsbRole.flashUart)],
      problem: UsbSerialProblem.driverMissing,
    ),
  ];

  @override
  Map<String, UsbSerialProblem> get problems => const {_held: UsbSerialProblem.inUse};

  @override
  Map<String, UsbLinkSought> get sought => Map.unmodifiable(_sought);

  @override
  void forget(String id) {
    forgotten.add(id);
    _sought.remove(id);
    notifyListeners();
  }
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      Future<(_Host, InMemoryRecoveryWaitsStore)> pump(WidgetTester tester) async {
        final host = _Host();
        final store = InMemoryRecoveryWaitsStore();
        await pumpApp(
          tester,
          const Scaffold(body: SingleChildScrollView(child: UsbBoardsPanel())),
          size: size,
          overrides: [
            usbLinkHostProvider.overrideWithValue(host),
            pairingWaitsStoreProvider.overrideWithValue(InMemoryPairingWaitsStore()),
            recoveryWaitsStoreProvider.overrideWithValue(store), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore()),
          ],
        );
        await tester.pump();
        return (host, store);
      }

      testWidgets("each port says what it is and why it could not be used; a board without its driver is named",
          (tester) async {
        await pump(tester);
        String role(String path) =>
            tester.widget<Text>(find.byKey(ValueKey('devices-usb-role-$path'))).data!;
        expect(role(_flash), _en.devicesUsbRoleFlash);
        expect(role(_own), _en.devicesUsbRoleNative);
        expect(role(_odd), _en.devicesUsbRoleUnknown);
        expect(find.text(_en.boardInstallPortInUse), findsOneWidget);
        expect(find.byKey(const ValueKey('devices-usb-problem-$_held')), findsOneWidget);
        expect(find.text(_en.devicesUsbDriverMissing(BoardProfile.e32r40t.model)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a board looked for shows its tries, one no longer looked for says so, and Forget stops it',
          (tester) async {
        final (host, _) = await pump(tester);
        expect(find.text(_en.devicesUsbSought('board-away', 3)), findsOneWidget);
        expect(find.text(_en.devicesUsbSoughtGaveUp('board-lost')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('devices-usb-forget-board-lost')));
        await tester.tap(find.byKey(const ValueKey('devices-usb-forget-board-lost')));
        await tester.pump();
        expect(host.forgotten, ['board-lost']);
        expect(find.text(_en.devicesUsbSoughtGaveUp('board-lost')), findsNothing);
        expect(find.text(_en.devicesUsbSought('board-away', 3)), findsOneWidget);
      });

      testWidgets('the search limits are edited beside the waits; a longest pause shorter than the first is refused',
          (tester) async {
        final (_, store) = await pump(tester);
        await tester.ensureVisible(find.byKey(const ValueKey('devices-waits-open')));
        await tester.tap(find.byKey(const ValueKey('devices-waits-open')));
        await tester.pumpAndSettle();
        expect(find.text(_en.devicesSearchTitle), findsOneWidget);
        final first = find.byKey(const ValueKey('devices-search-first'));
        final longest = find.byKey(const ValueKey('devices-search-longest'));
        await tester.ensureVisible(longest);
        await tester.enterText(first, '30');
        await tester.enterText(longest, '10');
        await tester.tap(find.byKey(const ValueKey('devices-waits-save')));
        await tester.pumpAndSettle();
        expect(find.text(_en.devicesSearchShorterThanFirst), findsOneWidget);
        expect(await store.read(), RecoveryWaits(), reason: 'nothing kept while a limit is refused');

        await tester.enterText(longest, '120');
        await tester.tap(find.byKey(const ValueKey('devices-waits-save')));
        await tester.pumpAndSettle();
        final kept = await store.read();
        expect(kept.value(RecoveryWait.first), 30);
        expect(kept.value(RecoveryWait.longest), 120);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('the sheet opens on the values this device keeps', (tester) async {
        await pump(tester);
        final kept = RecoveryWaits(const {RecoveryWait.giveUp: 90});
        unawaited(showPairingWaits(tester.element(find.byType(UsbBoardsPanel)), const PairingWaits(), kept));
        await tester.pumpAndSettle();
        final giveUp = find.byKey(const ValueKey('devices-search-giveUp'));
        await tester.ensureVisible(giveUp);
        expect(find.descendant(of: giveUp, matching: find.text('90')), findsOneWidget);
      });
    });
  }
}
