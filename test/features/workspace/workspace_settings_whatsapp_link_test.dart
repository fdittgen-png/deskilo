// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The settings of a business and the old column of its WhatsApp link: the page saves everything else and leaves the column alone.
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/members/data/in_memory_whatsapp_groups.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/go_route.dart';
import '../../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;
import '../../helpers/whatsapp_groups.dart';

void main() {
  testWidgets('the other settings are saved without the old column', (tester) async {
    const before = 'https://chat.whatsapp.com/EveryCode1';
    final repository = FakeWorkspaceRepository.withWorkspace();
    repository.workspaces[0] = repository.workspaces[0].copyWith(whatsappGroup: before);
    await pumpWorkspaceSettings(tester, repository: repository, section: 'community');
    await tester.enterText(find.byKey(const Key('workspaceSettingsInvitationTemplate')), 'Welcome');
    await tester.pump();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(repository.settingsSaves.single.toSettings().containsKey('whatsapp_group'), isFalse);
    expect(repository.settingsSaves.single.invitationTemplates.values, contains('Welcome'));
    expect(repository.workspaces[0].whatsappGroup, before);
  });

  testWidgets('a group changed on the page stamps the row anew, and the next Save names the new stamp', (tester) async {
    final repository = FakeWorkspaceRepository.withWorkspace();
    final stamp = kTestNow.add(const Duration(minutes: 5));
    repository.workspaces[0] = repository.workspaces[0].copyWith(system: SystemColumns(modifiedAt: kTestNow));
    final groups = InMemoryWhatsappGroups(
      const [everybody],
      me: () => 'me',
      isMeant: (_) => true,
      manages: () => true,
      onOlderLink: (_, link) async =>
          repository.workspaces[0] = repository.workspaces[0].copyWith(whatsappGroup: link, system: SystemColumns(modifiedAt: stamp)),
    );
    await pumpWorkspaceSettings(tester, repository: repository, whatsappGroups: groups, section: 'community');
    await tester.enterText(find.byKey(const Key('workspaceSettingsInvitationTemplate')), 'Welcome');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('whatsapp-older-apps')));
    await tester.tap(find.byKey(const ValueKey('whatsapp-older-apps')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
    await tester.pumpAndSettle();

    expect(repository.settingsSaves.single.expectedModifiedAt, stamp);
    expect(repository.settingsSaves.single.invitationTemplates.values, contains('Welcome'));
  });

  testWidgets('the search finds the groups by other words and opens them', (tester) async {
    await pumpWorkspaceSettings(tester, byRoute: true);
    await goToRoute(tester, '/workspace-overview');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'poster');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('search-result-page:whatsapp-groups')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whatsapp-group-add')).hitTestable(), findsOneWidget);
  });
}
