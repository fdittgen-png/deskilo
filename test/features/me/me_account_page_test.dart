// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5540 -- Me › Privacy and account, and the connected servers behind it, in the new shell: a chip leads to its part of
// the page and the part in sight marks its chip; a row ends in a chevron when it leads to another page, and no other row
// does; a setting opens in the panel of Me at the desk and from below on a phone; a server is connected through one door.
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/ui/me_kit/me_peek.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _phone = Size(390, 1600);
const _desk = Size(1440, 1600);

const _page = '/me/account';
const _list = 'me-account-list';

Finder _key(String key) => find.byKey(ValueKey(key));

Finder _in(String within, Finder what) => find.descendant(of: _key(within), matching: what);

/// The account page of the owner of one business.
Future<GoRouter> _open(
  WidgetTester tester, {
  Size size = _phone,
  Map<String, dynamic> features = const {},
  FakeProfileRepository? profile,
  List<ConnectedInstallation> connected = const [],
  LinkLauncher? launcher,
  List<Override> also = const [],
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: features),
    size: size,
    profile: profile,
    connectedSources: connected,
    launcher: launcher,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), ...also],
  );
  expect(await goTo(tester, router, _page), _page);
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The key [part] of a row is named by: its own, or that of the row it stands in.
String _rowOf(Element part) {
  String? key;
  bool unnamed(Element at) {
    if (at.widget.key case ValueKey<String>(:final value)) key = value;
    return key == null;
  }

  if (unnamed(part)) part.visitAncestorElements(unnamed);
  return key!;
}

/// The rows of the page that hold [what], from the first to the last.
List<String> _rows(Finder what) => [for (final part in _in(_list, what).evaluate()) _rowOf(part)];

ConnectedInstallation _server(String host) => ConnectedInstallation(
  endpoint: BackendEndpoint('https://$host.example', 'sb_publishable_$host'),
  account: '$host-user',
  installationId: 'i-$host',
);

void main() {
  testWidgets('the own WhatsApp number has its row whatever the business in front switched off', (tester) async {
    await _open(tester, features: const {'whatsappIntegration': false});
    await tapIn(tester, _list, _key('account-settings-tiles-whatsapp-title-profile'));
    expect(_key('whatsapp-dialog-save'), findsOneWidget);
  });

  testWidgets('one line of chips names the parts in the order of the page; a chip leads to its part, and the part a '
      'person has come to marks its chip', (tester) async {
    await _open(tester, size: const Size(390, 844));
    const parts = [
      ('me-section-0', 'Profile'),
      ('me-section-1', 'Who sees me'),
      ('me-section-2', 'Preferences'),
      ('me-section-5', 'Connections'),
      ('me-section-3', 'Help'),
    ];
    final chips = tester
        .widgetList<RawChip>(find.byType(RawChip))
        .where((chip) => '${chip.key}'.contains('me-section-'));
    expect([for (final chip in chips) (chip.key! as ValueKey<String>).value], [for (final (key, _) in parts) key]);

    Finder heading(String name) => _in(_list, find.widgetWithText(MeHeading, name));
    var above = double.negativeInfinity;
    for (final (key, name) in parts) {
      expect(_in(key, find.text(name)), findsOneWidget);
      final top = tester.getTopLeft(heading(name)).dy;
      expect(top, greaterThan(above), reason: '$name follows the part before it');
      above = top;
    }

    List<String> marked() => [for (final (key, _) in parts) if (dialChosen(tester, key)) key];
    expect(marked(), ['me-section-0'], reason: 'the page begins with who the person is');
    for (final (key, name) in parts.reversed) {
      await tester.ensureVisible(_key(key));
      await _tap(tester, _key(key));
      expect(marked(), [key]);
      expect(heading(name).hitTestable(), findsOneWidget, reason: '$name is in sight');
    }

    await tester.drag(_key(_list), const Offset(0, -9000));
    await tester.pumpAndSettle();
    expect(marked(), ['me-section-3'], reason: 'the end of the page is its last part');
    await tester.drag(_key(_list), const Offset(0, 9000));
    await tester.pumpAndSettle();
    expect(marked(), ['me-section-0']);
  });

  testWidgets('a row ends in a chevron when it leads to another page, and no other row does', (tester) async {
    final opened = <Uri>[];
    final router = await _open(
      tester,
      features: const {'mcpAccess': true, 'taskRecorder': true},
      launcher: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    const pages = {
      'settings-personal-info': '/me/account/personal',
      'settings-linked-accounts': '/me/account/linked',
      'me-privacy': '/me/account/privacy',
      'regional-formats': '/me/formats',
      'me-servers': '/me/account/connections',
      'settings-assistants': '/assistants',
      'settings-connect-assistant': '/assistants/connect',
      'settings-assistant-setup': '/settings/assistant-setup',
      'settings-assistant-policy': '/settings/assistants',
      'me-task-wizard': '/task-wizard',
    };
    expect(_rows(find.byIcon(Icons.chevron_right)), pages.keys);
    for (final MapEntry(key: row, value: address) in pages.entries) {
      await tapIn(tester, _list, _key(row));
      expect(router.state.uri.path, address, reason: row);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, _page, reason: '$row was opened over the page, and Back returns to it');
    }

    // A switch says itself what it does, and signing out is no page. Every other row is tried: what it opens opens over
    // the page. From the last to the first, so that a notice at the foot covers no row that comes after it.
    final switches = _rows(find.byType(Switch));
    final others = [
      for (final row in _rows(find.byType(ListTile)))
        if (!pages.containsKey(row) && !switches.contains(row) && row != 'me-sign-out') row,
    ];
    expect(others, containsAll(['settings-photo', 'account-settings-tiles-language-title', 'me-help']));
    for (final row in others.reversed) {
      await tapIn(tester, _list, _key(row));
      expect(router.state.uri.path, _page, reason: '$row has no chevron');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    // the guide is read outside the app, and its row says that instead
    expect(_in('me-help', find.byIcon(Icons.open_in_new)), findsOneWidget);
    expect(opened.single.path, endsWith('/guide/en.html'));
  });

  testWidgets('who answers for the installation is read over the page, so that row has no chevron', (tester) async {
    final router = await _open(
      tester,
      also: [
        instanceResponsiblesProvider.overrideWith(
          (ref) async => const InstanceResponsibles(
            installationId: 'inst-1',
            owners: [InstanceResponsible(name: 'Ada OWNER', email: 'ada@example.org')],
          ),
        ),
      ],
    );
    await tapIn(tester, _list, _key('instance-owner-tile'));
    expect(router.state.uri.path, _page);
    expect(find.text('ada@example.org'), findsOneWidget, reason: 'it opened over the page');
    expect(_in('instance-owner-tile', find.byIcon(Icons.chevron_right)), findsNothing);
  });

  for (final (size, place) in [
    (_desk, 'task-side-panel'),
    (const Size(700, 900), 'task-sheet'),
    (_phone, 'task-sheet'),
  ]) {
    final width = size.width.round();

    testWidgets('at $width every setting opens as $place, none as a dialog in the middle', (tester) async {
      // without the personal information the address is a setting of its own
      await _open(tester, size: size, features: const {'personalInfo': false});
      for (final (row, title, leave) in const [
        ('settings-address', 'Address', 'account-settings-dialogs-cancel'),
        ('account-settings-tiles-whatsapp-title-profile', 'WhatsApp', 'whatsapp-dialog-cancel'),
        ('account-settings-tiles-language-title', 'Language', 'me-sheet-close'),
        ('account-settings-tiles-theme-title', 'Theme', 'me-sheet-close'),
        ('settings-navigation', 'Navigation', 'me-sheet-close'),
      ]) {
        await tapIn(tester, _list, _key(row));
        expect(_in(place, find.widgetWithText(MeSheet, title)), findsOneWidget, reason: row);
        expect(find.byType(Dialog), findsNothing, reason: row);
        await _tap(tester, _key(leave));
        expect(_key(place), findsNothing, reason: '$row was left');
      }
    });

    testWidgets('at $width a number that was typed is asked about before it is lost, and leaving it saves nothing', (
      tester,
    ) async {
      final profile = FakeProfileRepository();
      await _open(tester, size: size, profile: profile);
      final before = profile.profiles.single;
      await tapIn(tester, _list, _key('account-settings-tiles-whatsapp-title-profile'));
      await tester.enterText(_key('whatsapp-number'), '30 123456');
      await tester.pump();
      await _tap(tester, _key('whatsapp-dialog-cancel'));
      expect(_key('unsaved-changes-dialog'), findsOneWidget);
      await _tap(tester, _key('unsaved-changes-keep'));
      expect(_in(place, find.text('30 123456')), findsOneWidget, reason: 'it is still there to be saved');
      await _tap(tester, _key('whatsapp-dialog-cancel'));
      await _tap(tester, _key('unsaved-changes-discard'));
      expect(_key(place), findsNothing);
      expect(profile.profiles.single, before);
    });

    testWidgets('at $width a person without a server connects the first from the page: one door, not two', (
      tester,
    ) async {
      final router = await _open(tester, size: size);
      await tapIn(tester, _list, _key('me-servers'));
      expect(router.state.uri.path, '/me/account/connections');
      expect(find.text('No other server is connected.'), findsOneWidget);
      expect(find.text('Connect a server'), findsOneWidget);
      expect(_key('connections-portal-connect'), findsNothing, reason: 'the head has no second way');
      expect(_key('me-page-more'), findsNothing, reason: 'nor is there one behind the three dots');

      await _tap(tester, _key('connections-none-connect'));
      expect(_in(place, _key('connection-dialog-url')), findsOneWidget);
      await _tap(tester, _key('connection-dialog-close'));
      expect(_key(place), findsNothing);
      expect(router.state.uri.path, '/me/account/connections');
    });

    testWidgets('at $width a person with a server connects the next from the head of the page: one door, not two', (
      tester,
    ) async {
      final router = await _open(tester, size: size, connected: [_server('other')]);
      await tapIn(tester, _list, _key('me-servers'));
      expect(_key('connection-https://other.example'), findsOneWidget);
      expect(_key('connections-none-connect'), findsNothing);
      expect(find.text('No other server is connected.'), findsNothing);

      // where the head has no room for its tool the tool stands behind the three dots
      if (_key('me-page-more').evaluate().isNotEmpty) await _tap(tester, _key('me-page-more'));
      await _tap(tester, _key('connections-portal-connect'));
      expect(_in(place, _key('connection-dialog-url')), findsOneWidget);
      await _tap(tester, _key('connection-dialog-close'));
      expect(_key(place), findsNothing);
      expect(router.state.uri.path, '/me/account/connections');
    });
  }
}
