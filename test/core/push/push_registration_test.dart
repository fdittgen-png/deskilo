// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person who leaves waits a few seconds at most for a server that does not answer, whether they sign out or end the
// connection to it, and also when that server still owes the answer to the registration before.
import 'dart:async';

import 'package:deskilo/core/net/net_timeouts.dart';
import 'package:deskilo/core/push/push_registration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A server that takes every request and never answers one.
PushServer _silent(String source) => PushServer(
  source: source,
  account: 'account',
  register: (_) => Completer<bool>().future,
  remove: (_) => Completer<void>().future,
);

void main() {
  testWidgets('signing out goes on although a server stays silent', (tester) async {
    final registration = PushRegistration(() async => [_silent(''), _silent('far')]);
    unawaited(registration.endpointIs('fcm:first'));
    await tester.pump();
    var left = false;
    unawaited(registration.signingOut().then((_) => left = true));
    await tester.pump(NetTimeouts.leaving - const Duration(milliseconds: 1));
    expect(left, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(left, isTrue);
    // what was asked before ends by itself
    await tester.pump(NetTimeouts.request * 2);
  });

  testWidgets('a connection ends although its server stays silent', (tester) async {
    final registration = PushRegistration(() async => [_silent('far')]);
    unawaited(registration.endpointIs('fcm:first'));
    await tester.pump(NetTimeouts.request);
    var ended = false;
    unawaited(registration.leave('far', () async => ended = true));
    await tester.pump(NetTimeouts.leaving - const Duration(milliseconds: 1));
    expect(ended, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(ended, isTrue);
  });
}
