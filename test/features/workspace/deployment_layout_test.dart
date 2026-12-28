// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the deployment page on the page standard: each group's name beside its ticks at the desk and above them on
// a phone, the preview a short task (a dialog at the desk), a board that could not be read said with its "Try again",
// and a deployment that failed said and done again without losing the ticks.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/theme/app_spacing.dart';
import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/presentation/widgets/deployment_preview_task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_deployment_repository.dart';
import '../../helpers/mock_providers.dart';

/// A board whose first [failReads] reads and first [failDeploys] deployments fail.
class _FlakyDeployments extends FakeDeploymentRepository {
  int failReads = 0;
  int failDeploys = 0;

  @override
  Future<List<DeployableEntity>> entities() async {
    if (failReads > 0) {
      failReads--;
      throw StateError('the registry could not be read');
    }
    return super.entities();
  }

  @override
  Future<DeploymentOutcome> deploy(String fromWorkspaceId, String toWorkspaceId, List<String> entities) async {
    if (failDeploys > 0) {
      failDeploys--;
      throw StateError('the deployment was refused');
    }
    return super.deploy(fromWorkspaceId, toWorkspaceId, entities);
  }
}

Future<_FlakyDeployments> _open(WidgetTester tester, Size size, {int failReads = 0, int failDeploys = 0}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final base = workspace.workspaces[0];
  workspace.workspaces
    ..clear()
    ..addAll([
      base.copyWith(pairId: 'pair-1', environment: 'dev'),
      base.copyWith(id: 'ws-prod', pairId: 'pair-1', environment: 'prod'),
    ]);
  workspace.serverDefaultWorkspaceId = base.id;
  final deployments = _FlakyDeployments()
    ..environments = {base.id: 'dev', 'ws-prod': 'prod'}
    ..diffs = {'services': (1, 0, 0), 'vat': (0, 0, 0)}
    ..failReads = failReads
    ..failDeploys = failDeploys;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(workspace: workspace, deployment: deployments),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/deployment'));
  await tester.pumpAndSettle();
  return deployments;
}

Future<void> _press(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('at the desk a group\'s name stands beside its ticks; the preview is a dialog', (tester) async {
    await _open(tester, const Size(1440, 1000));
    final section = tester.getRect(find.byKey(const ValueKey('deploy-section-configuration')));
    final card = tester.getRect(find.byKey(const ValueKey('deploy-card-configuration')));
    expect(card.left - section.left, greaterThanOrEqualTo(200), reason: 'the name takes the column on the left');
    expect(card.top, lessThanOrEqualTo(section.top + AppSpacing.xl + 1), reason: 'the card starts on the name\'s line');

    await _press(tester, 'deploy-entity-services');
    await _press(tester, 'deploy-preview');
    expect(find.byType(DeploymentPreviewTask), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget, reason: 'a short task at the desk is a dialog, not a phone sheet');
  });

  testWidgets('on a phone the name stands above its ticks and the main action stays in sight', (tester) async {
    await _open(tester, const Size(390, 844));
    final section = tester.getRect(find.byKey(const ValueKey('deploy-section-configuration')));
    final card = tester.getRect(find.byKey(const ValueKey('deploy-card-configuration')));
    expect(card.left, moreOrLessEquals(section.left, epsilon: 1));
    expect(card.top, greaterThan(section.top));
    expect(tester.getRect(find.byKey(const ValueKey('deploy-preview'))).bottom, lessThanOrEqualTo(844));
  });

  testWidgets('a board that could not be read is said with its Try again, which reads it', (tester) async {
    await _open(tester, const Size(1440, 1000), failReads: 1);
    expect(find.byKey(const ValueKey('deploy-read-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('deploy-entity-vat')), findsNothing, reason: 'a failed read is never an empty page');
    await _press(tester, 'inline-banner-action');
    expect(find.byKey(const ValueKey('deploy-read-failed')), findsNothing);
    expect(find.byKey(const ValueKey('deploy-entity-vat')), findsOneWidget);
  });

  testWidgets('a deployment that failed is said, writes nothing, and goes through on the next try', (tester) async {
    final deployments = await _open(tester, const Size(1440, 1000), failDeploys: 1);
    await _press(tester, 'deploy-entity-services');
    for (var attempt = 0; attempt < 2; attempt++) {
      await _press(tester, 'deploy-preview');
      await _press(tester, 'deploy-confirm');
      await _press(tester, 'deploy-final-confirm');
      if (attempt == 0) {
        expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
        expect(deployments.deployed, isEmpty);
        ScaffoldMessenger.of(tester.element(find.byKey(const ValueKey('deploy-preview')))).removeCurrentSnackBar();
        await tester.pump();
      }
    }
    expect(deployments.deployed.single.entities, ['services', 'vat'], reason: 'the ticks were kept for the retry');
    expect(find.byKey(const ValueKey('deploy-journal-dep-1')), findsOneWidget);
  });
}
