// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- Install, Update, Repair and Configure on a port, at a phone's width and at the desk's: the backup is said
// with what it holds and what becomes of it; the chip read is shown; the person is asked which model a shared chip is,
// and no answer writes nothing; each wait after the restart is named with its length; each refusal is said in words;
// a write that stopped offers Resume and Start again; an update and a repair ask only the package and the model, and
// pass the version the board said it runs; Configure finds the board by its hello, opens its use sheet, and waits for
// it on its new use (made-up values only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/board_readiness.dart';
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/devices/data/usb_link_hello.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/esp_rom/board_backup.dart';
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/i18n/rate_format.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/features/money/presentation/widgets/board_configure_task.dart';
import 'package:deskilo/features/money/presentation/widgets/board_install_task.dart';
import 'package:deskilo/features/money/presentation/widgets/board_model_question.dart';
import 'package:deskilo/features/money/providers/board_install_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/usb_link_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';
import '../../helpers/fake_file_drop.dart';
import '../../helpers/plan_places.dart';
import '../../helpers/pump_app.dart';
import 'board_setup_fakes.dart';

final _en = AppLocalizationsEn();
const _path = '/dev/cu.usbserial-0001';
const _id = 'a2fa6c72-0000-4000-8000-00000000000a';
const _target = (server: 'https://example.invalid', publicKey: 'public-test-key');
final _image = Uint8List.fromList(List.generate(4096, (i) => (i * 7) & 0xff));

Map<String, Uint8List> _package() => {
  'install.json': utf8.encode(
    jsonEncode({
      'format': 1,
      'profile': 'ideaspark_st7789_v1',
      'chip': 'esp32',
      'version': '1.5.0',
      ...flashFields,
      'images': [
        {'offset': 0x20000, 'file': 'deskilo_till.bin', 'size': _image.length, 'sha256': sha256.convert(_image).toString()},
      ],
    }),
  ),
  'deskilo_till.bin': _image,
};

/// The host with the board on [_path] said [hello] (none when null).
class _Host extends UsbLinkHost {
  _Host(this.hello) : super(ports: null, connect: null, installationHost: () => 'ref.supabase.co');

  final UsbLinkBoardHello? hello;

  @override
  Map<String, UsbLinkBoard> get boards => {if (hello case final h?) _path: UsbLinkBoard(_path, hello: h)};
}

class _Boards implements TillBoardPort {
  _Boards(this.list);

  final List<TillBoard> list;
  final calls = <String>[];

  @override
  Future<List<TillBoard>> boards(String workspaceId) async => list;

  @override
  Future<bool> setPurpose(String boardId, TillBoardPurpose purpose, {String? itemId}) async {
    calls.add('purpose $boardId ${purpose.wire}');
    return true;
  }

  @override
  Future<bool> setKiosk(String boardId, TillBoardPlace level) async {
    calls.add('kiosk $boardId ${level.id}');
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _paired = TillBoard(
  id: 'b1',
  tillId: 't1',
  tillName: 'Front counter',
  deviceId: _id,
  profile: BoardProfile.crowpanelP4,
  fingerprint: 'AB12-CD34',
  firmware: '1.5.0',
  status: TillBoardStatus.paired,
);

/// The same board with a payment it has not settled.
final _owing = TillBoard(
  id: 'b1',
  tillId: 't1',
  tillName: 'Front counter',
  deviceId: _id.toUpperCase(),
  profile: BoardProfile.crowpanelP4,
  fingerprint: 'AB12-CD34',
  firmware: '1.5.0',
  status: TillBoardStatus.paired,
  pending: TillBoardPending(
    requestId: 'c3fa6c72-0000-4000-8000-00000000000a',
    receiptId: 'd4fa6c72-0000-4000-8000-00000000000a',
    amountMinor: '450',
    currency: 'EUR',
    since: DateTime(2026, 12, 18),
  ),
);

const _sizes = [Size(390, 2400), Size(1440, 1600)];

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  for (final size in _sizes) {
    group('at ${size.width.toInt()}', () {
      Future<FakeInstaller> pump(
        WidgetTester tester, {
        BoardAction action = BoardAction.install,
        BoardInstallRecord? kept,
        FakeInstaller? installer,
        UsbLinkBoardHello? hello,
        ReadyWaits? waits,
        List<TillBoard> boards = const [_paired],
      }) async {
        final fake = installer ?? FakeInstaller();
        await pumpApp(
          tester,
          Scaffold(body: BoardInstallTask(path: _path, action: action, kept: kept)),
          size: size,
          overrides: [
            boardInstallTargetProvider.overrideWithValue(_target),
            boardInstallerProvider.overrideWithValue(fake),
            boardPackagePickerProvider.overrideWithValue(
              () async => [for (final MapEntry(:key, :value) in _package().entries) FakeDroppedFile(key, bytes: value)],
            ),
            usbLinkHostProvider.overrideWithValue(_Host(hello)),
            readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore(waits)),
            deviceScopeProvider.overrideWithValue((workspaceId: 'ws-1', owner: true)),
            tillBoardPortProvider.overrideWithValue(_Boards(boards)),
          ],
        );
        await tester.pumpAndSettle();
        return fake;
      }

      Future<void> start(WidgetTester tester, {bool network = true, bool asked = false}) async {
        await _tap(tester, 'board-install-pick');
        if (network) await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
        if (!asked) return _tap(tester, 'board-install-start');
        // the question opens while the write runs (its progress never settles): a few frames, then the answer
        await tester.ensureVisible(find.byKey(const ValueKey('board-install-start')));
        await tester.tap(find.byKey(const ValueKey('board-install-start')));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      Future<void> answer(WidgetTester tester, String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      testWidgets('an install says its backup, shows the chip, asks the model, and ends', (tester) async {
        final installer = await pump(tester, installer: FakeInstaller(ask: true));
        expect(_text(tester, 'board-install-backup-note'), _en.boardSetupBackupNote);
        await start(tester, asked: true);
        expect(find.byKey(const ValueKey('board-model-question')), findsOneWidget);
        expect(find.text(_en.boardSetupModelBody('ESP32')), findsOneWidget);
        await answer(tester, 'board-model-question-ideaspark');
        expect(installer.answers, [BoardProfile.ideaspark]);
        expect(_text(tester, 'board-install-chip'), _en.boardSetupChip('ESP32', '3.0', '24:0a:c4:12:34:56'));
        expect(_text(tester, 'board-install-step'), _en.boardInstallStepDone);
        expect(installer.calls.single.$2.action, BoardAction.install);
        expect(installer.calls.single.$2.settings!.revision, greaterThan(0));
        expect(tester.takeException(), isNull);
      });

      testWidgets('askBoardModel offers the model named first, and gives back the one tapped', (tester) async {
        BoardProfile? said;
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('ask'),
                onPressed: () async => said = await askBoardModel(
                  context,
                  const [BoardProfile.e32r40t, BoardProfile.ideaspark],
                  fakeChip,
                  named: BoardProfile.ideaspark,
                ),
                child: const Text('ask'),
              ),
            ),
          ),
          size: size,
        );
        await _tap(tester, 'ask');
        expect(find.text(_en.boardSetupModelTitle), findsOneWidget);
        final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).map((t) => t.key).toList();
        expect(tiles.first, const ValueKey('board-model-question-ideaspark'));
        await _tap(tester, 'board-model-question-e32r40t');
        expect(said, BoardProfile.e32r40t);
      });

      testWidgets('no model named writes nothing, and says so', (tester) async {
        await pump(tester, installer: FakeInstaller(ask: true));
        await start(tester, asked: true);
        await answer(tester, 'board-model-question-cancel');
        expect(_text(tester, 'board-install-failure'), _en.boardSetupModelNotConfirmed);
      });

      for (final (step, said) in [
        (BoardInstallStep.backingUp, _en.boardSetupStepBackingUp(ratePercentText(50, locale: 'en'))),
        (BoardInstallStep.verifying, _en.boardSetupStepVerifying),
        (BoardInstallStep.waitingHello, _en.boardSetupStepWaitingHello(45)),
        (BoardInstallStep.waitingState, _en.boardSetupStepWaitingState(20)),
        (BoardInstallStep.waitingReady, _en.boardSetupStepWaitingReady(90)),
      ]) {
        testWidgets('while it ${step.name}, the step is named with its length', (tester) async {
          final installer = FakeInstaller(
            holdAt: step,
            steps: [...writeSteps.take(6), BoardInstallStep.waitingHello, BoardInstallStep.waitingState, BoardInstallStep.waitingReady, BoardInstallStep.done],
          );
          await pump(
            tester,
            installer: installer,
            waits: ReadyWaits(const {ReadyWait.hello: 45, ReadyWait.state: 20, ReadyWait.ready: 90}),
          );
          await _tap(tester, 'board-install-pick');
          await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
          await tester.tap(find.byKey(const ValueKey('board-install-start')));
          await tester.pump();
          await tester.pump();
          expect(_text(tester, 'board-install-step'), said);
          installer.release();
          await tester.pumpAndSettle();
        });
      }

      testWidgets('a board on its USB link ends ready', (tester) async {
        await pump(tester);
        await _tap(tester, 'board-install-pick');
        await _tap(tester, 'board-install-model');
        await tester.tap(find.byKey(const ValueKey('board-install-model-crowpanelP4')).last);
        await tester.pumpAndSettle();
        await _tap(tester, 'board-install-start');
        expect(_text(tester, 'board-install-step'), _en.boardSetupStepDoneReady);
      });

      for (final (error, said) in [
        (const BoardWriteRefused(BoardWriteProblem.backupFailed), _en.boardSetupBackupFailed),
        (const EspVerifyFailed(0x20000), _en.boardInstallVerifyFailed),
        (const BoardNotReady(ReadyWait.hello, BoardNotReadyProblem.timedOut), _en.boardSetupNoHello(60)),
        (const BoardNotReady(ReadyWait.state, BoardNotReadyProblem.timedOut), _en.boardSetupNoState(30)),
        (const BoardNotReady(ReadyWait.ready, BoardNotReadyProblem.timedOut), _en.boardSetupNoReady(60)),
        (const BoardNotReady(ReadyWait.hello, BoardNotReadyProblem.otherBoard, 'B2'), _en.boardSetupOtherBoard('B2')),
        (const BoardNotReady(ReadyWait.ready, BoardNotReadyProblem.otherRole, 'tag'), _en.boardSetupOtherRole(_en.boardInstallRoleTag)),
        (const BoardNotReady(ReadyWait.ready, BoardNotReadyProblem.otherRevision, '3'), _en.boardSetupOtherRevision),
      ]) {
        testWidgets('an install stopped by $error is said, and offers to resume', (tester) async {
          final installer = FakeInstaller(error: error);
          await pump(tester, installer: installer);
          installer.left = const BoardInstallRecord(
            port: _path, action: BoardAction.install, profile: 'ideaspark_st7789_v1', version: '1.5.0', mac: 'm', restarted: true,
          );
          await start(tester);
          expect(_text(tester, 'board-install-failure'), said);
          expect(_text(tester, 'board-install-unfinished'), _en.boardSetupUnfinished);
          expect(find.text(_en.boardSetupResume), findsOneWidget);
        });
      }

      testWidgets('a write that stopped earlier offers Resume, and Start again gives it up', (tester) async {
        final installer = FakeInstaller(
          left: const BoardInstallRecord(port: _path, action: BoardAction.install, profile: 'ideaspark_st7789_v1', version: '1.5.0', mac: 'm'),
        );
        await pump(tester, installer: installer);
        expect(find.text(_en.boardSetupResume), findsOneWidget);
        await _tap(tester, 'board-install-start-again');
        expect(installer.dropped, [_path]);
        expect(find.text(_en.boardSetupResume), findsNothing);
        expect(find.text(_en.boardInstallStart), findsOneWidget);
      });

      testWidgets('an update asks only the package and model, and passes the version the board runs', (tester) async {
        final installer = await pump(tester, action: BoardAction.update, hello: const UsbLinkBoardHello(id: _id, firmware: '1.4.0'));
        expect(find.text(_en.boardSetupUpdateIntro(_path)), findsOneWidget);
        expect(find.byKey(const ValueKey('board-install-network-0')), findsNothing);
        expect(find.byKey(const ValueKey('board-install-role')), findsNothing);
        await start(tester, network: false);
        final job = installer.calls.single.$2;
        expect((job.action, job.knownVersion, job.settings), (BoardAction.update, '1.4.0', null));
        expect(_text(tester, 'board-install-step'), _en.boardSetupStepDoneWifi);
      });

      for (final (error, said) in [
        (const BoardWriteRefused(BoardWriteProblem.notNewer, '1.5.0'), _en.boardSetupNotNewer('1.5.0')),
        (const BoardWriteRefused(BoardWriteProblem.versionUnknown), _en.boardSetupVersionUnknown),
        (const BoardInstallOverlap(0x326000), _en.boardSetupKeptOverlap),
        (const BoardWriteRefused(BoardWriteProblem.flashSize), _en.boardSetupFlashSize),
        (const BoardWriteRefused(BoardWriteProblem.flashMode), _en.boardSetupFlashMode),
        (const FirmwarePackageRefused(FirmwarePackageProblem.badHeader), _en.boardInstallRefusedBadHeader),
        (const FirmwarePackageRefused(FirmwarePackageProblem.badPartitionTable), _en.boardInstallRefusedBadTable),
      ]) {
        testWidgets('an update refused ($error) says why', (tester) async {
          await pump(tester, action: BoardAction.update, installer: FakeInstaller(error: error));
          await start(tester, network: false);
          expect(_text(tester, 'board-install-failure'), said);
          expect(find.byKey(const ValueKey('board-install-instead')), findsNothing);
        });
      }

      testWidgets('#5257 an update of a board laid out otherwise says so and offers Install', (tester) async {
        await pump(
          tester,
          action: BoardAction.update,
          installer: FakeInstaller(error: const BoardWriteRefused(BoardWriteProblem.layoutChanged)),
        );
        await start(tester, network: false);
        expect(_text(tester, 'board-install-failure'), _en.boardSetupLayoutChanged);
        expect(find.byKey(const ValueKey('board-install-instead')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      group('#5257 an install that would remove what the board holds', () {
        const held = (identity: true, payment: false, sales: false, unknown: false, boardId: _id);

        testWidgets('askBoardErase asks first: a no leaves the board as it is, a yes installs', (tester) async {
          await pump(tester, installer: FakeInstaller(held: held));
          await start(tester, asked: true);
          expect(find.text(_en.boardSetupEraseIdentity), findsOneWidget);
          await answer(tester, 'board-erase-cancel');
          expect(_text(tester, 'board-install-failure'), _en.boardSetupEraseNotConfirmed);

          await tester.ensureVisible(find.byKey(const ValueKey('board-install-start')));
          await tester.tap(find.byKey(const ValueKey('board-install-start')));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          await answer(tester, 'board-erase-confirm');
          expect(_text(tester, 'board-install-step'), _en.boardInstallStepDone);
          expect(tester.takeException(), isNull);
        });

        testWidgets('says when it cannot read what the board holds', (tester) async {
          await pump(
            tester,
            installer: FakeInstaller(held: (identity: false, payment: false, sales: false, unknown: true, boardId: null)),
          );
          await start(tester, asked: true);
          expect(find.text(_en.boardSetupEraseUnknown), findsOneWidget);
          expect(tester.takeException(), isNull);
          await answer(tester, 'board-erase-cancel');
        });

        testWidgets('is refused while the business shows a payment of this board not settled', (tester) async {
          await pump(tester, installer: FakeInstaller(held: held), boards: [_owing]);
          await start(tester);
          expect(find.byKey(const ValueKey('board-erase-question')), findsNothing);
          expect(_text(tester, 'board-install-failure'), _en.boardSetupSalesKept);
        });
      });

      group('#5257 Restore', () {
        final kept = BoardInstallRecord(
          port: _path,
          action: BoardAction.update,
          profile: 'ideaspark_st7789_v1',
          version: '1.6.0',
          mac: fakeChip.mac,
          backup: 'held.bin',
          backupAt: DateTime(2026, 12, 18, 9),
        );

        testWidgets('asks for no package, says what it puts back, and ends', (tester) async {
          final installer = await pump(tester, action: BoardAction.restore, kept: kept);
          expect(find.textContaining('1.6.0'), findsOneWidget);
          expect(find.byKey(const ValueKey('board-install-pick')), findsNothing);
          expect(find.text(_en.suppliersRestore), findsWidgets);
          await _tap(tester, 'board-install-start');
          expect(installer.restored, [(_path, kept)]);
          expect(installer.calls, isEmpty);
          expect(_text(tester, 'board-install-step'), _en.boardSetupStepDoneRestored);
          expect(find.byKey(const ValueKey('board-install-proof-note')), findsNothing);
          expect(tester.takeException(), isNull);
        });

        for (final (error, said) in [
          (const BoardWriteRefused(BoardWriteProblem.laterSales), _en.boardSetupLaterSales),
          (const BoardWriteRefused(BoardWriteProblem.otherBoard), _en.boardSetupBackupOtherBoard),
          (const BoardBackupUnreadable(), _en.boardSetupBackupGone),
        ]) {
          testWidgets('refused ($error) says why', (tester) async {
            await pump(tester, action: BoardAction.restore, kept: kept, installer: FakeInstaller(error: error));
            await _tap(tester, 'board-install-start');
            expect(_text(tester, 'board-install-failure'), said);
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('an update of a board on Wi-Fi says that the way back is kept', (tester) async {
          await pump(tester, action: BoardAction.update);
          await start(tester, network: false);
          expect(_text(tester, 'board-install-proof-note'), _en.boardSetupProofNote);
        });
      });

      testWidgets('a repair writes the same package again, and a package of another version is said', (tester) async {
        final installer = await pump(
          tester,
          action: BoardAction.repair,
          installer: FakeInstaller(error: const BoardWriteRefused(BoardWriteProblem.notSame, '1.4.0')),
        );
        expect(find.text(_en.boardSetupRepairIntro(_path)), findsOneWidget);
        expect(find.text(_en.boardSetupRepair), findsWidgets);
        await start(tester, network: false);
        expect(installer.calls.single.$2.action, BoardAction.repair);
        expect(_text(tester, 'board-install-failure'), _en.boardSetupNotSame('1.4.0'));
      });

      group('Configure', () {
        Future<(FakeInstaller, _Boards)> configure(WidgetTester tester, {UsbLinkBoardHello? hello, List<TillBoard> boards = const [_paired], FakeInstaller? installer}) async {
          final fake = installer ?? FakeInstaller(steps: const [BoardInstallStep.waitingReady, BoardInstallStep.done]);
          final port = _Boards(boards);
          await pumpApp(
            tester,
            const Scaffold(body: BoardConfigureTask(path: _path, workspaceId: 'ws-1')),
            size: size,
            overrides: [
              boardInstallerProvider.overrideWithValue(fake),
              usbLinkHostProvider.overrideWithValue(_Host(hello)),
              tillBoardPortProvider.overrideWithValue(port),
              readyWaitsStoreProvider.overrideWithValue(InMemoryReadyWaitsStore()),
              pairingWaitsStoreProvider.overrideWithValue(InMemoryPairingWaitsStore()),
              recoveryWaitsStoreProvider.overrideWithValue(InMemoryRecoveryWaitsStore()),
              servicesProvider.overrideWith((ref) async => const []),
              planPlacesOfTest(planOf(const [(PlaceKind.level, 'l1', 'Ground', null)])),
            ],
          );
          await tester.pumpAndSettle();
          return (fake, port);
        }

        testWidgets('the board is given its use, and is waited for until it is ready on it', (tester) async {
          final (installer, port) = await configure(tester, hello: const UsbLinkBoardHello(id: _id));
          expect(find.text(_en.boardSetupConfigureIntro), findsOneWidget);
          await _tap(tester, 'board-configure-choose');
          await _tap(tester, 'device-board-purpose-kiosk');
          await _tap(tester, 'device-board-purpose-level');
          await _tap(tester, 'device-board-purpose-level-level-l1');
          await _tap(tester, 'device-board-purpose-save');
          expect(port.calls, ['kiosk b1 l1']);
          expect(installer.configured.single, (_path, (boardId: _id, role: 'kiosk', revision: null)));
          expect(_text(tester, 'board-configure-step'), _en.boardSetupStepDoneReady);
        });

        testWidgets('a board that does not come up on its new use is said so', (tester) async {
          await configure(
            tester,
            hello: const UsbLinkBoardHello(id: _id),
            installer: FakeInstaller(steps: const [BoardInstallStep.waitingReady], error: const BoardNotReady(ReadyWait.ready, BoardNotReadyProblem.otherRole, 'till')),
          );
          await _tap(tester, 'board-configure-choose');
          await _tap(tester, 'device-board-purpose-kiosk');
          await _tap(tester, 'device-board-purpose-level');
          await _tap(tester, 'device-board-purpose-level-level-l1');
          await _tap(tester, 'device-board-purpose-save');
          expect(_text(tester, 'board-configure-failure'), _en.boardSetupOtherRole(_en.tillTitle));
        });

        testWidgets('a board this business does not know yet is told to connect first', (tester) async {
          await configure(tester, hello: const UsbLinkBoardHello(id: 'someone-else'));
          expect(_text(tester, 'board-configure-unknown'), _en.boardSetupConfigureUnknown);
        });

        testWidgets('a port whose board said nothing yet is told to connect it first', (tester) async {
          await configure(tester);
          expect(_text(tester, 'board-configure-no-board'), _en.boardSetupConfigureNoBoard);
        });
      });
    });
  }
}
