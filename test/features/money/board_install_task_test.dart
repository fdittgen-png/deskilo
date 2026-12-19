// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- installing a board from Settings › Devices: the picked package names its board model, the networks typed and
// the installation's server and key reach the installer with the model the person confirmed, each step is shown and the
// end said; a form without a network or a package writes nothing and says why under the field; files without
// install.json are refused in words; a write that does not read back, or a board that does not answer, is said; without
// a known installation nothing can be installed (made-up values only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_settings.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:deskilo/features/money/presentation/widgets/board_install_task.dart';
import 'package:deskilo/features/money/providers/board_install_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _path = '/dev/cu.usbserial-0001';
const _target = (server: 'https://example.invalid', publicKey: 'public-test-key');

final _image = Uint8List.fromList(List.generate(4096, (i) => (i * 7) & 0xff));

Map<String, Uint8List> _package() => {
  'install.json': utf8.encode(
    jsonEncode({
      'format': 1,
      'profile': 'ideaspark_st7789_v1',
      'chip': 'esp32',
      'version': '1.5.0',
      'images': [
        {'offset': 0x20000, 'file': 'deskilo_till.bin', 'size': _image.length, 'sha256': sha256.convert(_image).toString()},
      ],
    }),
  ),
  'deskilo_till.bin': _image,
};

/// What the installer was asked, and what it does: each step with half the bytes written, then [error] if given.
class _Installer {
  _Installer({this.error});

  final Object? error;
  final calls = <(String, BoardInstallJob)>[];

  Future<void> call(
    String path,
    BoardInstallJob job, {
    void Function(BoardInstallStep step)? step,
    void Function(int written, int total)? progress,
  }) async {
    calls.add((path, job));
    step?.call(BoardInstallStep.connecting);
    step?.call(BoardInstallStep.checking);
    step?.call(BoardInstallStep.writing);
    progress?.call(50, 100);
    if (error case final e?) return Future<void>.error(e);
    step?.call(BoardInstallStep.restarting);
    step?.call(BoardInstallStep.done);
  }
}

Future<_Installer> _pump(
  WidgetTester tester, {
  Object? error,
  Map<String, Uint8List>? picked,
  BoardInstallTarget? target = _target,
}) async {
  final installer = _Installer(error: error);
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    const Scaffold(body: SingleChildScrollView(child: BoardInstallTask(path: _path))),
    overrides: [
      boardInstallTargetProvider.overrideWithValue(target),
      boardInstallerProvider.overrideWithValue(installer.call),
      boardPackagePickerProvider.overrideWithValue(
        () async => [
          for (final MapEntry(:key, :value) in (picked ?? _package()).entries) FakeDroppedFile(key, bytes: value),
        ],
      ),
    ],
  );
  return installer;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  testWidgets('the package, the networks and the installation reach the installer; each step is shown, then the end',
      (tester) async {
    final installer = await _pump(tester);
    expect(_text(tester, 'board-install-server'), _en.boardInstallServer('https://example.invalid'));
    await _tap(tester, 'board-install-pick');
    expect(_text(tester, 'board-install-package'), _en.boardInstallPackage('1.5.0', 'ideaspark_st7789_v1'));
    // the package names its model: it is offered in the field
    expect(find.text('ideaspark ST7789'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
    await tester.enterText(find.byKey(const ValueKey('board-install-password-0')), 'not-a-real-pass');
    await _tap(tester, 'board-install-start');

    expect(installer.calls, hasLength(1));
    final (path, job) = installer.calls.single;
    expect(path, _path);
    expect(job.boardProfile, 'ideaspark_st7789_v1');
    expect(job.files.keys, ['deskilo_till.bin']);
    final settings = job.settings!;
    expect(settings.networks, [(name: 'Studio', password: 'not-a-real-pass')]);
    expect((settings.server, settings.publicKey), ('https://example.invalid', 'public-test-key'));
    expect(settings.role, BoardRole.auto);
    expect(settings.language, 'en');
    expect(_text(tester, 'board-install-step'), _en.boardInstallStepDone);
    // installed: the button does not write the board a second time by a stray tap
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('board-install-start'))).onPressed, isNull);
  });

  testWidgets('without a package or a network nothing is written, and each says why under its field', (tester) async {
    final installer = await _pump(tester);
    await _tap(tester, 'board-install-start');
    expect(installer.calls, isEmpty);
    expect(find.text(_en.boardInstallPackageRequired), findsOneWidget);
    expect(find.text(_en.boardInstallModelRequired), findsOneWidget);
    expect(find.text(_en.boardInstallNoNetwork), findsOneWidget);

    await _tap(tester, 'board-install-pick');
    await _tap(tester, 'board-install-start');
    expect(installer.calls, isEmpty);
    expect(find.text(_en.boardInstallNoNetwork), findsOneWidget);
  });

  testWidgets('files without install.json are refused in words, and nothing can be installed from them', (tester) async {
    final installer = await _pump(tester, picked: {'deskilo_till.bin': _image});
    await _tap(tester, 'board-install-pick');
    expect(_text(tester, 'board-install-package'), _en.boardInstallRefusedUnreadable);
    await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
    await _tap(tester, 'board-install-start');
    expect(installer.calls, isEmpty);
  });

  for (final (error, said) in [
    (const EspVerifyFailed(0x20000), _en.boardInstallVerifyFailed),
    (const EspNoAnswer(0x08), _en.boardInstallNoAnswer),
    (StateError('the cable was pulled'), _en.boardInstallFailed),
  ]) {
    testWidgets('an install stopped by ${error.runtimeType} is said, and may be tried again', (tester) async {
      final installer = await _pump(tester, error: error);
      await _tap(tester, 'board-install-pick');
      await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
      await _tap(tester, 'board-install-start');
      expect(installer.calls, hasLength(1));
      expect(_text(tester, 'board-install-failure'), said);
      expect(find.byKey(const ValueKey('board-install-step')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('board-install-start'))).onPressed, isNotNull);
    });
  }

  // #5125 -- the port refused, each reason in the words the person can act on
  for (final (problem, said) in [
    (UsbSerialProblem.inUse, _en.boardInstallPortInUse),
    (UsbSerialProblem.accessDenied, _en.boardInstallPortDenied),
    (UsbSerialProblem.driverMissing, _en.boardInstallDriverMissing),
    (UsbSerialProblem.gone, _en.boardInstallPortGone),
    (UsbSerialProblem.timedOut, _en.boardInstallNoAnswer),
    (UsbSerialProblem.failed, _en.boardInstallFailed),
  ]) {
    testWidgets('a port refused as ${problem.name} is said as such', (tester) async {
      await _pump(tester, error: UsbSerialRefused('COM4', problem, code: 5));
      await _tap(tester, 'board-install-pick');
      await tester.enterText(find.byKey(const ValueKey('board-install-network-0')), 'Studio');
      await _tap(tester, 'board-install-start');
      expect(_text(tester, 'board-install-failure'), said);
    });
  }

  testWidgets('while the installation is not known, it is said and nothing can be installed', (tester) async {
    await _pump(tester, target: null);
    expect(_text(tester, 'board-install-server'), _en.boardInstallNoServer);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('board-install-start'))).onPressed, isNull);
  });
}
