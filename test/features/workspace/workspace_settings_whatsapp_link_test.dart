// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The link of the WhatsApp group in the workspace settings: what is no invitation is said under the field and not sent, a link that was
// there before stays as it is, and a refusal of the server is told with everything typed still there.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_settings_save.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, PostgrestException, SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;

const _field = Key('workspaceSettingsWhatsappGroup');
const _problem = 'Must be a chat.whatsapp.com invite link';

void main() {
  /// Enters [link], and an [invitation] beside it, and presses Save.
  Future<void> enter(WidgetTester tester, String link, {String? invitation}) async {
    await tester.enterText(find.byKey(_field), link);
    if (invitation != null) await tester.enterText(find.byKey(const Key('workspaceSettingsInvitationTemplate')), invitation);
    await tester.pump();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();
  }

  /// Saves the settings on a server that refuses them with [detail], under the code all values it does not take share.
  Future<void> refusedWith(String detail) => SupabaseWorkspaceRepository(
    SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'code': DkCode.dkx02, 'message': 'refused', 'details': detail, 'hint': null}),
          400,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
  ).saveWorkspaceSettings(
    'ws-1',
    const WorkspaceSettingsSave(
      expectedModifiedAt: null,
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      whatsappGroup: 'https://chat.whatsapp.com/EveryCode2',
      address: '',
      defaultLocale: '',
      deskOpacity: 100,
      invitationTemplates: {},
      newMemberDefaults: null,
    ),
  );

  test('the refusal of the server is known by its detail, not by its code alone', () async {
    await expectLater(refusedWith('whatsapp_group_not_shown'), throwsA(isA<WhatsappGroupNotShown>()));
    await expectLater(refusedWith('whatsapp_link_malformed'), throwsA(isA<PostgrestException>()));
  });

  testWidgets('a link with more than an invitation in it is told under the field and not sent', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'community');
    await enter(tester, 'https://chat.whatsapp.com/EveryCode1#top');
    expect(find.descendant(of: find.byKey(_field), matching: find.text(_problem)), findsOneWidget);
    expect(workspace.settingsSaves, isEmpty);

    await enter(tester, 'https://chat.whatsapp.com/EveryCode1?later=1');
    expect(find.text(_problem), findsNothing);
    expect(workspace.settingsSaves.single.whatsappGroup, 'https://chat.whatsapp.com/EveryCode1?later=1');
  });

  testWidgets('a link that was there before and is no whole invitation keeps no other setting from being saved', (tester) async {
    const before = 'https://chat.whatsapp.com/';
    final repository = FakeWorkspaceRepository.withWorkspace();
    repository.workspaces[0] = repository.workspaces[0].copyWith(whatsappGroup: before);
    await pumpWorkspaceSettings(tester, repository: repository, section: 'community');
    await enter(tester, 'https://chat.whatsapp.com/x');
    expect(repository.settingsSaves, isEmpty);

    await enter(tester, before, invitation: 'Welcome');
    expect(find.text(_problem), findsNothing);
    expect(repository.settingsSaves.single.whatsappGroup, before);
    expect(repository.settingsSaves.single.invitationTemplates.values, contains('Welcome'));
  });

  testWidgets('a link for a group that is not shown to everybody is refused in a sentence, and stays typed', (tester) async {
    final workspace = await pumpWorkspaceSettings(tester, section: 'community')
      ..settingsFailure = const WhatsappGroupNotShown();
    await enter(tester, 'https://chat.whatsapp.com/EveryCode2');
    expect(find.textContaining('its link is not changed here'), findsOneWidget);
    expect(find.text('Workspace saved.'), findsNothing);
    expect(find.text('https://chat.whatsapp.com/EveryCode2'), findsOneWidget);

    workspace.settingsFailure = null;
    expect(workspace.lastWhatsappGroup, isNull, reason: 'nothing was written');
    await enter(tester, '', invitation: 'Welcome');
    expect(workspace.lastWhatsappGroup, isEmpty, reason: 'the rest is saved');
  });
}
