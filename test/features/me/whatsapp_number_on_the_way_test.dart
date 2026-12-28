// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever has no WhatsApp number writes it where they tap: the field of the profile opens over the conversation, also for a
// person without a business, and for a conversation on another installation the number is written there.

import 'dart:convert';

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installation_providers.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/demo/data/connected_installations.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_sheet.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/profile/presentation/widgets/whatsapp_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _other = 'https://other.example';

Finder _key(String key) => find.byKey(ValueKey(key));

/// A server with one conversation with Ana, which asks for the own number until it [has] one.
class _Server extends FakeMessengerRepository {
  _Server(this.conversation, this.has) {
    inboxRows.add({
      'context_kind': 'account',
      'context_id': conversation,
      'title': 'Ana',
      'last_body': 'Are you in tomorrow?',
      'last_at': '2026-07-15T08:00:00Z',
      'unread': 0,
      'peer_id': 'ana',
    });
  }

  final String conversation;
  final bool Function() has;

  /// Whether the number was shared, or taken back.
  final shares = <bool>[];

  @override
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages}) async =>
      has()
          ? const WhatsappHandover(WhatsappState.ready, number: '+33612345678', asked: true)
          : const WhatsappHandover(WhatsappState.mineMissing, asked: true);

  @override
  Future<void> shareWhatsapp(MessageContextKind kind, String contextId, {required bool on}) async => shares.add(on);
}

/// The other installation as this device reaches it: it writes down what it is asked to change, or is [down].
class _Installations extends FakeConnectedInstallations {
  final written = <http.Request>[];
  bool down = false;

  late final _client = SupabaseClient(
    _other,
    'sb_publishable_test',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      if (down) return http.Response('{"message":"down"}', 500, request: request);
      written.add(request);
      return http.Response('', 204, request: request);
    }),
  );

  /// Signs the person in there, under the account they have there.
  Future<void> signIn() async {
    String part(Object value) => base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    const none = <String, Object?>{};
    const user = {
      'id': 'u-remote',
      'aud': 'authenticated',
      'app_metadata': none,
      'user_metadata': none,
      'created_at': '2026-01-01T00:00:00Z',
    };
    await _client.auth.recoverSession(jsonEncode({
      'access_token': '${part({'alg': 'none'})}.${part({'sub': 'u-remote', 'exp': 4102444800})}.x',
      'refresh_token': 'r',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': 4102444800,
      'user': user,
    }));
  }

  @override
  Future<T> use<T>(String source, Future<T> Function(SupabaseClient) action) =>
      source == _other ? action(_client) : super.use(source, action);
}

/// Opens [conversation] in Me, for a person who is in no business.
Future<void> _open(
  WidgetTester tester, {
  required String conversation,
  required _Server home,
  _Server? far,
  _Installations? installations,
  FakeProfileRepository? profile,
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    messenger: home,
    profile: profile,
    size: const Size(1440, 1000),
    connectedSources: [
      if (far != null)
        const ConnectedInstallation(endpoint: BackendEndpoint(_other, 'key'), account: 'u-remote', installationId: 'far'),
    ],
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      if (far != null) messengerRepositoryProvider.overrideWith((ref, source) => source == _other ? far : home),
      if (installations != null) connectedInstallationsProvider.overrideWithValue(installations),
    ],
  );
  await goTo(tester, router, '/me/messages');
  await _tap(tester, 'inbox-entry-$conversation');
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String number) async {
  await tester.enterText(_key('whatsapp-number'), number);
  await tester.pump();
  await _tap(tester, 'whatsapp-dialog-save');
}

void main() {
  late FakeProfileRepository profile;
  bool mine() => profile.profiles.single.whatsapp.isNotEmpty;

  setUp(() => profile = FakeProfileRepository());

  testWidgets('a person in no business writes the number over the conversation, and the sheet opens by itself', (tester) async {
    await _open(tester, conversation: 'c-ana', home: _Server('c-ana', mine), profile: profile);
    await _tap(tester, 'whatsapp-handover');
    expect(find.byType(WhatsappDialog), findsOneWidget);
    expect(_key('context-thread'), findsOneWidget, reason: 'the conversation stays below');
    await _enter(tester, '+33 6 12 34 56 78');
    expect(profile.profiles.single.whatsapp, '+33612345678');
    expect(find.byType(WhatsappHandoverSheet), findsOneWidget);
  });

  testWidgets('saving the field empty is no answer while the conversation waits for a number', (tester) async {
    await _open(tester, conversation: 'c-ana', home: _Server('c-ana', mine), profile: profile);
    await _tap(tester, 'whatsapp-handover');
    await _tap(tester, 'whatsapp-dialog-save');
    expect(find.text('Please enter your WhatsApp number first.'), findsOneWidget);
    expect(find.byType(WhatsappDialog), findsOneWidget);
  });

  testWidgets('cancelling the field ends the way quietly', (tester) async {
    await _open(tester, conversation: 'c-ana', home: _Server('c-ana', mine), profile: profile);
    await _tap(tester, 'whatsapp-handover');
    await _tap(tester, 'whatsapp-dialog-cancel');
    expect(find.byType(WhatsappDialog), findsNothing);
    expect(find.byType(WhatsappHandoverSheet), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(mine(), isFalse);
  });

  testWidgets('sharing without a number opens the same field, and shares once it is written', (tester) async {
    final home = _Server('c-ana', mine);
    await _open(tester, conversation: 'c-ana', home: home, profile: profile);
    await _tap(tester, 'whatsapp-asked-share');
    expect(home.shares, isEmpty);
    await _enter(tester, '+33 6 12 34 56 78');
    expect(home.shares, [true]);
  });

  testWidgets('for a conversation on another installation the number is written there, and the way goes on', (tester) async {
    final there = _Installations();
    await there.signIn();
    await _open(
      tester,
      conversation: 'c-far',
      home: _Server('c-ana', mine),
      far: _Server('c-far', () => there.written.isNotEmpty),
      installations: there,
      profile: profile,
    );
    await _tap(tester, 'whatsapp-handover');
    expect(find.byType(WhatsappDialog), findsOneWidget);
    expect(find.textContaining('other.example'), findsWidgets, reason: 'the field says where the number is kept');
    await _enter(tester, '+33 6 12 34 56 78');
    final written = there.written.single;
    expect(written.method, 'PATCH');
    expect(written.url.path, '/rest/v1/profiles');
    expect(written.url.queryParameters['id'], 'eq.u-remote');
    expect((jsonDecode(written.body) as Map)['whatsapp'], '+33612345678');
    expect(mine(), isFalse, reason: 'the number here is another one, and stays as it is');
    expect(find.byType(WhatsappHandoverSheet), findsOneWidget);
  });

  testWidgets('an installation that does not take the number is told about, and what was typed stays', (tester) async {
    final there = _Installations()..down = true;
    await there.signIn();
    await _open(
      tester,
      conversation: 'c-far',
      home: _Server('c-ana', mine),
      far: _Server('c-far', () => there.written.isNotEmpty),
      installations: there,
      profile: profile,
    );
    await _tap(tester, 'whatsapp-handover');
    await _enter(tester, '+33 6 12 34 56 78');
    expect(find.text('Could not save the WhatsApp number'), findsOneWidget);
    expect(find.text('+33 6 12 34 56 78'), findsOneWidget);
    there.down = false;
    await _tap(tester, 'whatsapp-dialog-save');
    expect(find.byType(WhatsappHandoverSheet), findsOneWidget);
  });
}
