// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way to the disposal of client records: one line on the privacy desk, on a phone and at the desk, for whoever
// administers the client records while they are on, and for nobody else; and in the app itself, from the members too.
import 'package:deskilo/app/client_record_disposal_link.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/members/presentation/screens/privacy_admin_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';
import '../../../ux/desk_walk_kit.dart';

void main() {
  const link = ValueKey('record-disposal-link');

  /// The privacy desk at [size] for a person holding [held].
  Future<void> show(WidgetTester tester, Size size, Set<WorkspacePermission> held, {bool on = true}) async {
    await pumpApp(
      tester,
      null,
      size: size,
      router: GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => PrivacyAdminScreen(desk: (_) => const SizedBox.shrink(), notice: const ClientRecordDisposalLink())),
          GoRoute(path: Routes.membersRecordDisposal, builder: (_, _) => const Text('the disposal')),
        ],
      ),
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        myPermissionsProvider.overrideWithValue(held),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.memberDataExport,
          if (on) WorkspaceFeature.clientRecords,
        }),
      ],
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final from in ['/members', '/members/privacy']) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('in the app at ${size.width.toInt()} the line on $from opens the page of the disposal', (tester) async {
        await openWalkPage(tester, from, size);
        await tester.ensureVisible(find.byKey(link));
        await tester.pump();
        await tester.tap(find.byKey(link));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const ValueKey('record-disposal')), findsOneWidget);
      });
    }
  }

  const administers = {WorkspacePermission.managePrivacy, WorkspacePermission.administerClientRecords};
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} the record administrator goes from the privacy desk to the disposal', (tester) async {
      await show(tester, size, administers);
      await tester.tap(find.byKey(link));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('the disposal'), findsOneWidget);
    });

    testWidgets('at ${size.width.toInt()} nobody else sees the line, nor anybody while the records are off', (tester) async {
      await show(tester, size, {WorkspacePermission.managePrivacy, WorkspacePermission.readClientRecords});
      expect(find.byKey(const ValueKey('privacy-admin-record')), findsOneWidget);
      expect(find.byKey(link), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await show(tester, size, administers, on: false);
      expect(find.byKey(const ValueKey('privacy-admin-record')), findsOneWidget);
      expect(find.byKey(link), findsNothing);
    });
  }
}
