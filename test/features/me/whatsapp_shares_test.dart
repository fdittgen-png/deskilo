// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me, Who sees what: with whom the WhatsApp number is shared one by one, and the way to take it back from each of them.

import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows Me, Who sees what, for a person whose shares [messenger] holds.
Future<void> _pump(WidgetTester tester, FakeMessengerRepository messenger) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    messenger: messenger,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/account');
  await openMoreSharing(tester);
}

void main() {
  testWidgets('one line says with how many it is shared, and each is taken back alone', (tester) async {
    final messenger = FakeMessengerRepository()..whatsappShared.addAll({'u-ana': 'Ana', 'u-bo': 'Bo'});
    await _pump(tester, messenger);
    expect(find.text('Shared with 2 people'), findsOneWidget);
    await tapIn(tester, 'me-account-list', _key('me-whatsapp-shares'));
    expect(_key('me-whatsapp-shares-sheet'), findsOneWidget);
    await tester.tap(_key('whatsapp-share-end-u-ana'));
    await tester.pumpAndSettle();
    expect(messenger.whatsappShared.keys, ['u-bo']);
    expect(_key('whatsapp-share-u-ana'), findsNothing);
    expect(_key('whatsapp-share-u-bo'), findsOneWidget);
  });

  testWidgets('shared with nobody, there is no line', (tester) async {
    await _pump(tester, FakeMessengerRepository());
    expect(_key('me-whatsapp-shares'), findsNothing);
  });
}
