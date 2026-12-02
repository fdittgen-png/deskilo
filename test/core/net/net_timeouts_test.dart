// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4420 -- every network wait has one name in NetTimeouts; the numbers are pinned here so moving a call
// site to its name never changes how long the app waits, and a change to a wait is a visible decision.
import 'package:deskilo/core/net/net_timeouts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each kind of wait keeps its length', () {
    expect(NetTimeouts.versionProbe, const Duration(seconds: 8));
    expect(NetTimeouts.authSettings, const Duration(seconds: 10));
    expect(NetTimeouts.serverRead, const Duration(seconds: 12));
    expect(NetTimeouts.request, const Duration(seconds: 20));
    expect(NetTimeouts.fileSave, const Duration(seconds: 30));
    expect(NetTimeouts.platformRead, const Duration(seconds: 3));
    expect(NetTimeouts.publicService, const Duration(seconds: 10));
    expect(NetTimeouts.provisioning, const Duration(minutes: 3));
  });

  test('a start-up probe gives up before a read a person waits on', () {
    expect(NetTimeouts.versionProbe < NetTimeouts.serverRead, isTrue);
    expect(NetTimeouts.serverRead < NetTimeouts.request, isTrue);
  });
}
