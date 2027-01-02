// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever is invited to a business on a connected server is sent to that server: by the personal invitation, by the code
// of the business and by the step of the setup.
import 'dart:async';

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/links/web_app_address.dart';
import 'package:deskilo/core/share/text_sharer.dart';
import 'package:deskilo/features/workspace/domain/invite_uri.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_code_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/invite_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_invite_step.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _far = BackendEndpoint('https://far.example', 'sb_publishable_far_server');

/// The open business lives on the connected server.
class _Elsewhere extends SelectedWorkspaceHost {
  _Elsewhere(this.workspaceId);
  final String workspaceId;
  @override
  ({String workspaceId, String source})? build() => (workspaceId: workspaceId, source: _far.url);
}

void main() {
  late List<String> shared;
  late FakeWorkspaceRepository repo;
  late Workspace business;

  /// Shows [page] for a business that lives on another server while [elsewhere], else on the person's own. [connected]
  /// are the servers the person is connected to.
  Future<void> pump(
    WidgetTester tester,
    Widget Function(BuildContext) page, {
    bool elsewhere = true,
    List<ConnectedInstallation> connected = const [ConnectedInstallation(endpoint: _far, account: 'far-user', installationId: 'inst-far')],
  }) async {
    shared = [];
    repo = FakeWorkspaceRepository.withWorkspace();
    business = repo.workspaces.first;
    await pumpApp(
      tester,
      Scaffold(body: Builder(builder: page)),
      size: const Size(1200, 1600),
      overrides: [
        ...standardTestOverrides(workspace: repo, connectedSources: connected),
        if (elsewhere) selectedWorkspaceHostProvider.overrideWith(() => _Elsewhere(business.id)),
        if (elsewhere) currentWorkspaceProvider.overrideWith((ref) async => business),
        browserPageProvider.overrideWithValue(Uri.parse('https://app.example.org/?utm=1#/workspace-code')),
        textSharingProvider.overrideWithValue((text) async {
          shared.add(text);
          return TextShareOutcome.shared;
        }),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// Opens the personal invitation and shares it.
  Future<void> invite(WidgetTester tester) async {
    unawaited(showInviteSheet(tester.element(find.byType(Scaffold).first), workspace: business, role: InviteRole.user));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('invite-share')));
    await tester.tap(find.byKey(const ValueKey('invite-share')));
    await tester.pumpAndSettle();
  }

  /// The server the code on the page names.
  BackendEndpoint? qrTarget(WidgetTester tester) =>
      InvitationReader.read(tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel).target?.endpoint;

  testWidgets('the personal invitation names the server of the business', (tester) async {
    await pump(tester, (_) => const SizedBox.shrink());
    await invite(tester);
    expect(shared.single, contains('https://app.example.org/#/join?'));
    expect(InvitationReader.read(shared.single).target?.endpoint.url, _far.url);
  });

  testWidgets('the code of the business names the server of the business', (tester) async {
    await pump(tester, (_) => const WorkspaceCodeScreen());
    expect(qrTarget(tester)?.url, _far.url);
    expect(qrTarget(tester)?.key, _far.key);
  });

  testWidgets('the setup step names the server of the business', (tester) async {
    await pump(tester, (_) => SetupInviteStep(workspace: business));
    expect(qrTarget(tester)?.url, _far.url);
    expect(qrTarget(tester)?.key, _far.key);
  });

  testWidgets('a business on the own server names that server in all three', (tester) async {
    await pump(tester, (_) => const WorkspaceCodeScreen(), elsewhere: false);
    final own = qrTarget(tester);
    expect(own, isNotNull);
    expect(own!.url, isNot(_far.url));
    await invite(tester);
    expect(shared.single, contains(Uri.parse(own.url).host));
    await pump(tester, (_) => SetupInviteStep(workspace: business), elsewhere: false);
    expect(qrTarget(tester)?.url, own.url);
  });

  testWidgets('without the connection nothing is sent and no code is made', (tester) async {
    await pump(tester, (_) => const SizedBox.shrink(), connected: const []);
    await invite(tester);
    expect(shared, isEmpty);
    expect(repo.mintedInvitations, isEmpty);
    expect(find.byKey(const ValueKey('invite-share')), findsOneWidget, reason: 'the sheet stays open for another try');
  });

  testWidgets('without the connection the pages show no code and offer another try', (tester) async {
    for (final page in <Widget Function()>[
      () => const WorkspaceCodeScreen(),
      () => SetupInviteStep(workspace: business),
    ]) {
      await pump(tester, (_) => page(), connected: const []);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.byKey(const ValueKey('business-server-retry')), findsWidgets);
    }
  });
}
