// SPDX-License-Identifier: AGPL-3.0-or-later
// #5124 -- Settings › Devices gives no code for a board without Wi-Fi until this device checked it on its cable, on a
// phone and on a desk:
// - each way the check stops is said in its own words: another device to use (no Try again), no board here, a busy
//   port, the server failing, a refusal, nothing in time;
// - a retry that succeeds gives the code once; the same board scanned again shows that code again, never a second one;
//   the wait for the board to take it ends taken, or timed out with Wait again;
// - a touch board set to `auto` (its QR names a one-time value) connects itself: Connect, no code to type, then it is
//   waited for until it is listed for approval.
// - this device's waits are edited beside the boards on its cables, and a value out of range is refused under its field.
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_till_board.dart';
import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/core/devices/board_proof.dart';
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/devices/data/usb_link_hello.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/scan/front_camera.dart';
import 'package:deskilo/core/scan/qr_scan_widget.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/presentation/screens/devices_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/pairing_waits_sheet.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/usb_link_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_clock.dart';

final _l10n = AppLocalizationsEn();
const _installation = 'ref.supabase.co';
const _id = '11111111-1111-4111-8111-111111111111';
const _hash = 'ab12cd3400000000000000000000000000000000000000000000000000000000';
final _usbQr = demoTillBoardQr.replaceFirst('board=ideaspark_st7789_v1', 'board=elecrow_p4_101_v1');
const _nonce = '0123456789abcdef0123456789abcdef';
final _touchAutoQr = '${demoTillBoardQr.replaceFirst('board=ideaspark_st7789_v1', 'board=lcdwiki_e32r40t_v1')}&n=$_nonce';

/// This computer as a host of boards, as the check sees it.
class _Host extends UsbLinkHost {
  _Host({this.hosts = true, this.board = true, this.busyPort = false, this.answer = 'right', this.reach = true})
    : super(ports: null, connect: null, installationHost: () => _installation);

  final bool hosts, board, busyPort;
  String answer;
  bool? reach;
  int challenges = 0;

  @override
  bool get available => hosts;

  @override
  Map<String, UsbLinkBoard> get boards =>
      board ? {'/dev/cu.usb1': const UsbLinkBoard('/dev/cu.usb1', hello: UsbLinkBoardHello(id: _id))} : const {};

  @override
  Set<String> get busy => busyPort ? {'/dev/cu.usb2'} : const {};

  @override
  String get installation => _installation;

  @override
  Future<BoardProofAnswer?> challenge(String path, List<int> challenge, {required Duration within}) async {
    challenges++;
    if (answer == 'silent') return null;
    final mac = answer == 'wrong' ? '00' * 32 : boardProofMac(challenge: challenge, id: _id, host: _installation, secretHash: _hash);
    return BoardProofAnswer(challenge: boardChallengeHex(challenge), id: _id, host: _installation, mac: mac);
  }

  @override
  Future<bool?> reachable({required Duration within}) async => reach;
}

class _Boards implements TillBoardPort {
  final list = <TillBoard>[];
  final calls = <String>[];

  @override
  Future<List<TillBoard>> boards(String workspaceId) async => [...list];

  @override
  Future<TillBoardCode> code(String workspaceId, String tillId, DeviceCode scanned) async {
    calls.add('code $tillId ${scanned.id}');
    return TillBoardCode(id: 'c${calls.length}', code: 'K7M2-9QXR-4TNB', expiresAt: kTestNow.add(const Duration(minutes: 5)));
  }

  @override
  Future<bool> cancelCode(String codeId) async {
    calls.add('cancel $codeId');
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _listed = TillBoard(
  id: 'b9',
  tillId: 't1',
  tillName: 'Front counter',
  deviceId: _id,
  profile: BoardProfile.crowpanelP4,
  fingerprint: 'AB12-CD34',
  firmware: '1.4.0',
  status: TillBoardStatus.pendingApproval,
);

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await _frames(tester);
}

/// The page with [host], the connect task open, and the QR [qr] scanned.
Future<({_Boards port, void Function(String) scan})> _pump(WidgetTester tester, Size size, UsbLinkHost host, String qr) async {
  final port = _Boards();
  late ValueChanged<String> emit;
  await pumpApp(
    tester,
    const DevicesScreen(cameraAvailable: true, workspaceId: 'ws-1', owner: true),
    size: size,
    overrides: [
      usbLinkHostProvider.overrideWithValue(host),
      clockProvider.overrideWithValue(FixedClock(kTestNow)), realClockProvider.overrideWithValue(FixedClock(kTestNow)),
      pairingWaitsStoreProvider.overrideWithValue(InMemoryPairingWaitsStore()),
      recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore()),
      tillBoardPortProvider.overrideWithValue(port),
      tillDrawerProvider('ws-1').overrideWith((ref) async => const [DrawerTill(id: 't1', name: 'Front counter', active: true)]),
      frontCameraStoreProvider.overrideWithValue(InMemoryFrontCameraStore()),
      qrScanWidgetBuilderProvider.overrideWithValue(({required onCode, bool front = true}) {
        emit = onCode;
        return const SizedBox(key: ValueKey('fake-camera'));
      }),
    ],
  );
  await _frames(tester);
  await _tap(tester, const ValueKey('device-pairing-connect-open'));
  emit(qr);
  await _frames(tester);
  return (port: port, scan: emit);
}

Future<void> _chooseTillAndGetCode(WidgetTester tester) async {
  await _tap(tester, const ValueKey('device-pairing-till'));
  await tester.tap(find.text('Front counter').last);
  await _frames(tester);
  await _tap(tester, const ValueKey('device-pairing-get-code'));
}

/// Lets a wait still running end before the test does (one poll past its limit).
Future<void> _drain(WidgetTester tester) async {
  await tester.pump(PairingWaits.claimPoll * 2);
  await tester.pump(const Duration(minutes: 3));
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      final reasons = <String, (_Host Function(), String, bool)>{
        'otherDevice': (() => _Host(hosts: false), _l10n.devicePairingStopOtherDevice, false),
        'noRelay': (() => _Host(board: false), _l10n.devicePairingStopNoRelay, true),
        'portBusy': (() => _Host(board: false, busyPort: true), _l10n.devicePairingStopPortBusy, true),
        'serverFailure': (() => _Host(reach: false), _l10n.devicePairingStopServerFailure, true),
        'refused': (() => _Host(answer: 'wrong'), _l10n.devicePairingStopRefused, true),
        'timedOut': (() => _Host(answer: 'silent'), _l10n.devicePairingStopTimedOut, true),
      };
      for (final MapEntry(key: reason, value: (host, text, retry)) in reasons.entries) {
        testWidgets('a board without Wi-Fi stopped for $reason: said in words, and no code is offered', (tester) async {
          final r = await _pump(tester, size, host(), _usbQr);
          expect(find.byKey(ValueKey('device-pairing-stop-$reason')), findsOneWidget);
          expect(find.text(text), findsOneWidget);
          expect(find.byKey(const ValueKey('device-pairing-till')), findsNothing, reason: 'no till, no code');
          expect(find.byKey(const ValueKey('device-pairing-retry')), retry ? findsOneWidget : findsNothing);
          expect(r.port.calls, isEmpty);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('the installation not answering in time is a time-out too', (tester) async {
        await _pump(tester, size, _Host(reach: null), _usbQr);
        expect(find.byKey(const ValueKey('device-pairing-stop-timedOut')), findsOneWidget);
      });

      testWidgets('a retry that succeeds gives the code once; scanned again, the same code is shown, never a second', (tester) async {
        final host = _Host(answer: 'silent');
        final r = await _pump(tester, size, host, _usbQr);
        expect(find.byKey(const ValueKey('device-pairing-stop-timedOut')), findsOneWidget);
        host.answer = 'right';
        await _tap(tester, const ValueKey('device-pairing-retry'));
        expect(host.challenges, 2);
        await _chooseTillAndGetCode(tester);
        expect(r.port.calls, ['code t1 $_id']);
        expect(find.text(_l10n.devicePairingCode('K7M2-9QXR-4TNB')), findsOneWidget, reason: 'a touch board types it');
        expect(find.byKey(const ValueKey('device-pairing-claim-waiting')), findsOneWidget);

        // another board read, then this one again: its pending code, no new registration and no new check
        r.scan(demoTillBoardQr);
        await _frames(tester);
        r.scan(_usbQr);
        await _frames(tester);
        expect(host.challenges, 2);
        expect(find.byKey(const ValueKey('device-pairing-code-given')), findsOneWidget);
        expect(r.port.calls, ['code t1 $_id']);

        // nothing took it within the wait: Wait again; then the board is listed and the wait ends taken
        await tester.pump(const Duration(seconds: PairingWaits.defaultClaimSeconds + 4));
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-claim-timedOut')), findsOneWidget);
        r.port.list.add(_listed);
        await _tap(tester, const ValueKey('device-pairing-claim-action'));
        await tester.pump(PairingWaits.claimPoll);
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-claim-taken')), findsOneWidget);
        expect(find.text(_l10n.devicePairingClaimTaken), findsOneWidget);
        await _drain(tester);
      });

      testWidgets('Stop waiting ends the wait and keeps the code; Withdraw ends both', (tester) async {
        final r = await _pump(tester, size, _Host(), _usbQr);
        await _chooseTillAndGetCode(tester);
        await _tap(tester, const ValueKey('device-pairing-claim-action'));
        expect(find.byKey(const ValueKey('device-pairing-claim-cancelled')), findsOneWidget);
        expect(find.byKey(const ValueKey('device-pairing-code-given')), findsOneWidget);
        await _tap(tester, const ValueKey('device-pairing-withdraw'));
        expect(r.port.calls.last, 'cancel c1');
        expect(find.byKey(const ValueKey('device-pairing-code-given')), findsNothing);
        await _drain(tester);
      });

      testWidgets('a touch board set to auto connects itself: Connect, no code to type, waited for until listed', (tester) async {
        final r = await _pump(tester, size, _Host(hosts: false), _touchAutoQr);
        expect(find.byKey(const ValueKey('device-pairing-usb-host')), findsNothing, reason: 'a board with Wi-Fi is not checked');
        await _tap(tester, const ValueKey('device-pairing-till'));
        await tester.tap(find.text('Front counter').last);
        await _frames(tester);
        expect(find.widgetWithText(FilledButton, _l10n.mcpConsentApprove), findsOneWidget, reason: 'the button reads Connect');
        await _tap(tester, const ValueKey('device-pairing-get-code'));
        expect(find.byKey(const ValueKey('device-pairing-connects-itself')), findsOneWidget);
        expect(find.text(_l10n.devicePairingCode('K7M2-9QXR-4TNB')), findsNothing, reason: 'nothing is typed on it');
        r.port.list.add(_listed);
        await tester.pump(PairingWaits.claimPoll);
        await _frames(tester);
        expect(find.byKey(const ValueKey('device-pairing-claim-taken')), findsOneWidget);
        await _drain(tester);
      });

      testWidgets("this device's waits are edited beside its boards; a value out of range is refused under its field",
          (tester) async {
        final store = InMemoryPairingWaitsStore();
        await pumpApp(
          tester,
          const DevicesScreen(cameraAvailable: false, workspaceId: 'ws-1', owner: true),
          size: size,
          overrides: [
            usbLinkHostProvider.overrideWithValue(_Host(board: false)),
            pairingWaitsStoreProvider.overrideWithValue(store),
            recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore()),
            clockProvider.overrideWithValue(FixedClock(kTestNow)), realClockProvider.overrideWithValue(FixedClock(kTestNow)),
            tillBoardPortProvider.overrideWithValue(_Boards()),
          ],
        );
        await _frames(tester);
        await _tap(tester, const ValueKey('devices-waits-open'));
        expect(find.text(_l10n.devicesWaitsTitle), findsWidgets);
        await tester.enterText(find.byKey(const ValueKey('devices-wait-claim')), '2');
        await _tap(tester, const ValueKey('devices-waits-save'));
        expect(find.text(_l10n.devicesWaitsInvalid(PairingWaits.minSeconds, PairingWaits.maxSeconds)), findsOneWidget);
        expect(await store.read(), const PairingWaits(), reason: 'nothing kept while a value is refused');
        await tester.enterText(find.byKey(const ValueKey('devices-wait-claim')), '300');
        await _tap(tester, const ValueKey('devices-waits-save'));
        expect((await store.read()).claimSeconds, 300);
        await tester.pump(const Duration(seconds: 5));
      });
    });
  }

  testWidgets('a store that cannot keep the waits says so in the sheet, which stays open; never the generic sentence',
      (tester) async {
    await pumpApp(
      tester,
      Builder(builder: (context) => TextButton(onPressed: () => showPairingWaits(context, const PairingWaits(), RecoveryWaits()), child: const Text('open'))),
      overrides: [pairingWaitsStoreProvider.overrideWithValue(_Unwritable()), recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore())],
    );
    await tester.tap(find.text('open'));
    await _frames(tester);
    await _tap(tester, const ValueKey('devices-waits-save'));
    // a storage failure has no refusal of its own: the form says the save failed and where to report it
    expect(find.textContaining(causeUnknown(_l10n, _l10n.kitCommitFailed)), findsOneWidget);
    expect(find.text(_l10n.workspaceGenericError), findsNothing);
    expect(find.byKey(const ValueKey('devices-waits-save')), findsOneWidget, reason: 'the sheet stays open to send again');
  });

  testWidgets('waits this device cannot read are said with Try again, never opened on a guess', (tester) async {
    await pumpApp(
      tester,
      const PairingWaitsButton(),
      overrides: [pairingWaitsStoreProvider.overrideWithValue(_Unwritable(readable: false)), recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()), readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore())],
    );
    await _frames(tester);
    expect(find.byKey(const ValueKey('devices-waits-open')), findsNothing);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
  });
}

/// A device storage that refuses to keep (and, with [readable] false, to give back) the waits.
class _Unwritable implements PairingWaitsStore {
  _Unwritable({this.readable = true});

  final bool readable;

  @override
  Future<PairingWaits> read() async => readable ? const PairingWaits() : throw const FileSystemException('storage unreadable');

  @override
  Future<void> write(PairingWaits waits) async => throw const FileSystemException('storage full');
}
