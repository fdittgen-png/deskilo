// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check and go live" inside the whole app, behind the real router and its guards: where a press leads is only seen
// there, since a page may turn the person away.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/domain/sample_data.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/providers/sample_data_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'mock_providers.dart';

/// Everything the guide asks for is done: nothing keeps the business from going live.
final everythingReady = SetupStatus.fromJson({
  'steps': [
    {
      'step': 'basics',
      'milestone': 'bookable',
      'required': true,
      'state': 'ready',
      'route': '/workspace-settings',
    },
  ],
  'milestones': [
    {
      'milestone': 'bookable',
      'applies': true,
      'required': 1,
      'ready': 1,
      'reached': true,
    },
  ],
});

/// The sample data of one test business: a [batch] until it is cleared.
class SampleDataOnServer implements SampleDataRepository {
  SampleDataOnServer({this.batch});

  SampleDataBatch? batch;

  /// The next clear is answered with the batch still open.
  bool keepsIt = false;

  /// While set, whether there is any cannot be read.
  bool unread = false;

  /// From the moment it is cleared, whether there is any left cannot be read.
  bool unreadOnceCleared = false;

  @override
  Future<SampleDataBatch?> status(String workspaceId) async =>
      unread ? throw const FormatException('no answer') : batch;

  @override
  Future<SampleDataBatch> fill(String workspaceId, String requestId) async =>
      throw UnimplementedError();

  @override
  Future<SampleDataBatch> clear(String workspaceId, String batchId) async {
    final cleared = batch!;
    if (keepsIt) return cleared;
    batch = null;
    unread = unreadOnceCleared;
    return SampleDataBatch(
      id: cleared.id,
      clearedAt: kTestNow,
      counts: cleared.counts,
    );
  }
}

/// Opens "Check and go live" of the business that is first in [workspaces], in a window of [size].
Future<void> openLaunchPage(
  WidgetTester tester, {
  required FakeWorkspaceRepository workspaces,
  SetupStatus? status,
  SampleDataRepository? sampleData,
  WorkspaceClockRepository? clocks,
  FakeWorkspaceRoles? roles,
  Size size = const Size(390, 1600),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  workspaces.serverDefaultWorkspaceId = workspaces.workspaces.first.id;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: workspaces,
          localSetup: FakeLocalSetupRepository(
            status: status ?? everythingReady,
          ),
          workspaceClocks: clocks,
          roles: roles,
        ),
        sampleDataRepositoryProvider.overrideWithValue(
          sampleData ?? SampleDataOnServer(),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  launchRouter(tester).go('/setup/launch');
  await tester.pumpAndSettle();
}

/// The router of the app under test.
GoRouter launchRouter(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first));

/// The address the person stands on.
String placeOf(WidgetTester tester) => launchRouter(tester).state.uri.path;

/// The one test business of its owner: [FakeWorkspaceRepository.withWorkspace] marked as a test.
FakeWorkspaceRepository oneTestBusiness({
  Map<String, dynamic> featureFlags = const {},
}) {
  final workspaces = FakeWorkspaceRepository.withWorkspace(
    featureFlags: featureFlags,
  );
  workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(
    environment: 'dev',
  );
  return workspaces;
}
