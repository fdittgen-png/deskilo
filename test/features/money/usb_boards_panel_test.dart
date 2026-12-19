// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- Settings › Devices on a computer that hosts boards on its cables: a port is listed with "Connect through this
// computer"; connected, it says it waits until the board's hello names it, then names the board; Stop closes its port;
// a port that cannot be opened is said so; where the platform has no serial port nothing shows.
// #4466 -- a free port offers to install a board on it where this computer can write one, and opens the install task.
// A port the person did not allow (Android) says so on its row; a board answering without the link is told to update.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:deskilo/features/money/presentation/widgets/board_install_task.dart';
import 'package:deskilo/features/money/presentation/widgets/usb_boards_panel.dart';
import 'package:deskilo/features/money/providers/board_install_providers.dart';
import 'package:deskilo/features/money/providers/usb_link_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';
import 'board_setup_fakes.dart';

final _en = AppLocalizationsEn();
const _path = '/dev/cu.usbmodem21201';

class _Port implements UsbSerialPort {
  final fromBoard = StreamController<List<int>>();
  final written = <List<int>>[];
  bool closed = false;

  @override
  String get path => _path;

  @override
  Stream<List<int>> get bytes => fromBoard.stream;

  @override
  void write(List<int> data) => written.add(data);

  @override
  Future<void> close() async {
    closed = true;
    unawaited(fromBoard.close());
  }
}

/// Ports the person allows one by one, as on Android: this one is refused.
class _RefusedPorts extends _Ports implements UsbSerialAccess {
  @override
  Future<UsbSerialAccessResult> request(String path) async => UsbSerialAccessResult.refused;

  @override
  Stream<void> get changes => const Stream.empty();
}

class _Ports implements UsbSerialPorts {
  _Ports({this.opens = true});

  final bool opens;
  final port = _Port();

  @override
  List<String> list() => const [_path];

  @override
  UsbSerialPort open(String path) => opens ? port : throw StateError('busy');
}

Future<_Ports> _pump(
  WidgetTester tester, {
  bool available = true,
  bool opens = true,
  bool installs = false,
  bool refuses = false,
}) async {
  final ports = refuses ? _RefusedPorts() : _Ports(opens: opens);
  await pumpApp(
    tester,
    const Scaffold(body: UsbBoardsPanel()),
    overrides: [
      if (installs) boardInstallerProvider.overrideWithValue(FakeInstaller()),
      usbLinkHostProvider.overrideWithValue(
        UsbLinkHost(
          ports: available ? ports : null,
          connect: available
              ? (host, port) async =>
                    throw StateError('no installation in this test')
              : null,
          installationHost: () => 'ref.supabase.co',
        ),
      ),
    ],
  );
  await tester.pump();
  return ports;
}

void main() {
  testWidgets(
    'a port connected says it waits, then names the board by its hello; Stop closes the port',
    (tester) async {
      final ports = await _pump(tester);
      expect(find.text(_en.devicesUsbTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('devices-usb-connect-$_path')),
      );
      await tester.pump();
      expect(find.text(_en.devicesUsbWaiting), findsOneWidget);

      ports.port.fromBoard.add(
        UsbLinkFrame(
          stream: 0,
          kind: UsbLinkKind.hello,
          payload: utf8.encode('{"id":"a2fa6c72","fw":"1.4.0"}'),
        ).encode(),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text(_en.devicesUsbBoard('a2fa6c72', '1.4.0')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('devices-usb-stop-$_path')));
      // the relay stops, then the port closes: in real time, not the test's fake clock
      await tester.runAsync(
        () => untilReal(() => ports.port.closed, what: 'the port closing'),
      );
      await tester.pump();
      expect(ports.port.closed, isTrue);
      expect(
        find.byKey(const ValueKey('devices-usb-connect-$_path')),
        findsOneWidget,
      );
    },
  );

  testWidgets('a port that cannot be opened is said so, and stays to connect', (
    tester,
  ) async {
    await _pump(tester, opens: false);
    await tester.tap(find.byKey(const ValueKey('devices-usb-connect-$_path')));
    await tester.pump();
    expect(find.text(_en.devicesUsbFailed), findsOneWidget);
    expect(
      find.byKey(const ValueKey('devices-usb-connect-$_path')),
      findsOneWidget,
    );
  });

  testWidgets('where the platform has no serial port nothing shows', (
    tester,
  ) async {
    await _pump(tester, available: false);
    expect(find.byKey(const ValueKey('devices-usb')), findsNothing);
  });

  testWidgets('without a way to write a board on this computer, a free port offers no install', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('devices-usb-install-$_path')), findsNothing);
  });

  testWidgets('installing on a free port opens the install task for that port', (tester) async {
    await _pump(tester, installs: true);
    await tester.tap(find.byKey(const ValueKey('devices-usb-install-$_path')));
    await tester.pumpAndSettle();
    expect(find.byType(BoardInstallTask), findsOneWidget);
    expect(find.text(_en.boardInstallIntro(_path)), findsOneWidget);
  });

  testWidgets('a port the person did not allow says so on its row, and stays to connect', (tester) async {
    final ports = await _pump(tester, refuses: true);
    await tester.tap(find.byKey(const ValueKey('devices-usb-connect-$_path')));
    await tester.pump();
    expect(find.byKey(const ValueKey('devices-usb-refused-$_path')), findsOneWidget);
    expect(find.text(_en.devicesUsbRefused), findsOneWidget);
    expect(find.text(_en.devicesUsbFailed), findsNothing);
    expect(ports.port.fromBoard.hasListener, isFalse, reason: 'a refused port is never opened');
    expect(find.byKey(const ValueKey('devices-usb-connect-$_path')), findsOneWidget);
  });

  testWidgets('a board answering with its log, not the link, is told to update its firmware', (tester) async {
    final ports = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('devices-usb-connect-$_path')));
    await tester.pump();
    ports.port.fromBoard.add(utf8.encode('I (312) boot: ESP-IDF v5.1 2nd stage bootloader\r\n' * 60));
    await tester.pump();
    await tester.pump();
    expect(find.text(_en.devicesUsbOutdated), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('devices-usb-stop-$_path')));
    await tester.runAsync(() => untilReal(() => ports.port.closed, what: 'the port closing'));
  });
}
