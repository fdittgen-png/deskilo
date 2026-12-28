// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me, Who sees what: with whom the WhatsApp number is shared one by one, and the way to take it back from each of them.

import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/me/presentation/whatsapp_shares_tile.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

/// A second installation the person is connected with.
const _other = ConnectedInstallation(
  endpoint: BackendEndpoint('https://elsewhere.test', 'sb_publishable_b'),
  account: 'local-b',
  installationId: 'inst-b',
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows Me, Who sees what, for a person whose shares [messenger] holds.
/// [elsewhere] holds those on a second installation the person is connected with.
Future<void> _pump(WidgetTester tester, FakeMessengerRepository messenger, {FakeMessengerRepository? elsewhere}) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    messenger: messenger,
    connectedSources: [if (elsewhere != null) _other],
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      if (elsewhere != null)
        messengerRepositoryProvider.overrideWith((ref, source) => source.isEmpty ? messenger : elsewhere),
    ],
  );
  await goTo(tester, router, '/me/account');
  await openMoreSharing(tester);
}

/// A messenger that does not say with whom the number is shared while it is [silent].
class _Silent extends FakeMessengerRepository {
  bool silent = true;

  @override
  Future<List<WhatsappShare>> whatsappShares() async =>
      silent ? throw Exception('no connection') : await super.whatsappShares();
}

void main() {
  testWidgets('one line says with how many it is shared, and each is taken back alone', (tester) async {
    final messenger = FakeMessengerRepository()..whatsappShared.addAll({'u-ana': 'Ana', 'u-bo': 'Bo'});
    await _pump(tester, messenger);
    expect(find.text('Shared with 2 people'), findsOneWidget);
    await tapIn(tester, 'me-account-list', _key('me-whatsapp-shares'));
    expect(find.byType(WhatsappSharesSheet), findsOneWidget);
    await tester.tap(_key('whatsapp-share-end-u-ana'));
    await tester.pumpAndSettle();
    expect(messenger.whatsappShared.keys, ['u-bo']);
    expect(_key('whatsapp-share-u-ana'), findsNothing);
    expect(_key('whatsapp-share-u-bo'), findsOneWidget);
  });

  testWidgets('the shares of a second installation count too, and each is taken back where it is held', (tester) async {
    final messenger = FakeMessengerRepository()..whatsappShared['u-ana'] = 'Ana';
    final elsewhere = FakeMessengerRepository()..whatsappShared['u-ana'] = 'Ana B.';
    await _pump(tester, messenger, elsewhere: elsewhere);
    expect(find.text('Shared with 2 people'), findsOneWidget);
    await tapIn(tester, 'me-account-list', _key('me-whatsapp-shares'));
    await tester.tap(_key('whatsapp-share-end-u-ana-${_other.endpoint.host}'));
    await tester.pumpAndSettle();
    expect(elsewhere.whatsappShared, isEmpty);
    expect(messenger.whatsappShared.keys, ['u-ana']);
  });

  testWidgets('an installation that does not answer is said to be one, and asked again on demand', (tester) async {
    final elsewhere = _Silent();
    await _pump(tester, FakeMessengerRepository(), elsewhere: elsewhere);
    final unread = _key('me-whatsapp-shares-unavailable-${_other.endpoint.host}');
    expect(unread, findsOneWidget);
    expect(find.textContaining(_other.endpoint.host), findsOneWidget);
    expect(_key('me-whatsapp-shares'), findsNothing);
    elsewhere
      ..silent = false
      ..whatsappShared['u-bo'] = 'Bo';
    await tapIn(tester, 'me-account-list', find.descendant(of: unread, matching: find.byKey(const ValueKey('inline-banner-action'))));
    expect(unread, findsNothing);
    expect(find.text('Shared with 1 person'), findsOneWidget);
  });

  testWidgets('shared with nobody, there is no line', (tester) async {
    await _pump(tester, FakeMessengerRepository());
    expect(_key('me-whatsapp-shares'), findsNothing);
  });
}
