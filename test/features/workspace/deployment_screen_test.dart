// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #988/#990 — the deployment between the two sides of a pair: the
// registry listed, requirements ticked along, the preview before the
// deploy, the journal with a way back, and the permission that decides
// the direction.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_deployment_repository.dart';
import '../../helpers/mock_providers.dart';

Future<(FakeWorkspaceRepository, FakeDeploymentRepository)> _pump(
  WidgetTester tester, {
  bool onDev = true,
  bool viewerOwner = true,
  Map<String, dynamic> flags = const {},
  List<Deployment> journal = const [],
  String? targetCountry,
  Map<String, List<ConfigurationRefusal>> left = const {},
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  final base = workspace.workspaces[0];
  final dev = base.copyWith(
    pairId: 'pair-1',
    environment: 'dev',
    countryCode: targetCountry ?? base.countryCode,
  );
  final prod = base.copyWith(id: 'ws-prod', pairId: 'pair-1', environment: 'prod');
  workspace.workspaces
    ..clear()
    ..addAll(onDev ? [dev, prod] : [prod, dev]);
  // #1823 — the person was last on the first side listed.
  workspace.serverDefaultWorkspaceId = workspace.workspaces.first.id;
  if (!viewerOwner) {
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: true);
  }
  final deployment = FakeDeploymentRepository()
    ..environments = {dev.id: 'dev', 'ws-prod': 'prod'}
    ..diffs = {'services': (1, 0, 0), 'vat': (0, 0, 0), 'document_design': (0, 1, 0)}
    ..left = left
    ..journalRows.addAll(journal);
  await tester.binding.setSurfaceSize(const Size(900, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(
        workspace: workspace, deployment: deployment),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/deployment'));
  await tester.pumpAndSettle();
  return (workspace, deployment);
}

/// Scrolls the list of the page to [key]: the parts are more than fit on it.
Future<void> _reach(WidgetTester tester, Key key) async {
  final list = find
      .descendant(of: find.byKey(const ValueKey('deploy-list')), matching: find.byType(Scrollable))
      .first;
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: list);
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  test('withRequirements ticks what an entity needs, transitively', () {
    final picked =
        withRequirements(['tariffs'], FakeDeploymentRepository.defaultRegistry);
    expect(picked, {'tariffs', 'vat'});
    expect(withRequirements(['roles'], FakeDeploymentRepository.defaultRegistry),
        {'roles'});
    // #1004 — the plan needs the accessories it names and the sites it
    // stands on, and accessories need the VAT rates.
    expect(
        withRequirements(['floor_plan'], FakeDeploymentRepository.defaultRegistry),
        {'floor_plan', 'accessories', 'sites', 'vat'});
  });

  testWidgets('from the dev, an owner pulls the prod in — preview, the last '
      'word, the journal with the way back', (tester) async {
    final (workspace, deployment) = await _pump(tester);
    final devId = workspace.workspaces.first.id;
    expect(find.byKey(const ValueKey('deploy-entity-vat')), findsOneWidget);
    expect(find.byKey(const ValueKey('deploy-journal-empty')), findsOneWidget);
    expect(find.text('Pull from Real…'), findsOneWidget);
    expect(find.text('Deploy to Real…'), findsNothing);

    // Ticking services ticks VAT along.
    await _reach(tester, const ValueKey('deploy-entity-services'));
    await tester.tap(find.byKey(const ValueKey('deploy-entity-services')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(const ValueKey('deploy-entity-vat')))
            .value,
        isTrue);

    await _reach(tester, const ValueKey('deploy-preview'));
    await tester.tap(find.byKey(const ValueKey('deploy-preview')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deploy-preview-services')), findsOneWidget);
    expect(find.text('+1 · ~0 · −0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deploy-confirm')));
    await tester.pumpAndSettle();

    // #1006 — the last word: cancel writes nothing.
    expect(find.byKey(const ValueKey('deploy-final-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deploy-final-cancel')));
    await tester.pumpAndSettle();
    expect(deployment.deployed, isEmpty);

    await _reach(tester, const ValueKey('deploy-preview'));
    await tester.tap(find.byKey(const ValueKey('deploy-preview')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-final-confirm')));
    await tester.pumpAndSettle();

    expect(deployment.deployed, hasLength(1));
    expect(deployment.deployed.single.to, devId);
    expect(deployment.deployed.single.from, 'ws-prod');
    expect(deployment.deployed.single.entities, ['services', 'vat']);
    expect(find.byKey(const ValueKey('deploy-journal-dep-1')), findsOneWidget);

    await _reach(tester, const ValueKey('deploy-rollback-dep-1'));
    await tester.tap(find.byKey(const ValueKey('deploy-rollback-dep-1')));
    await tester.pumpAndSettle();
    expect(deployment.rolledBack, ['dep-1']);
    expect(find.byKey(const ValueKey('deploy-rollback-dep-1')), findsNothing);
  });

  testWidgets('a row that stays out is named with its reason before the deployment and after it', (tester) async {
    await _pump(tester, onDev: false, left: const {
      'document_design': [
        ConfigurationRefusal(
            entity: 'price_rules', code: ConfigurationRefusalCode.unlinked, name: 'Studio', field: 'place'),
      ],
    });
    await _reach(tester, const ValueKey('deploy-entity-document_design'));
    await tester.tap(find.byKey(const ValueKey('deploy-entity-document_design')));
    await tester.pumpAndSettle();
    await _reach(tester, const ValueKey('deploy-preview'));
    await tester.tap(find.byKey(const ValueKey('deploy-preview')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deploy-preview-left')), findsOneWidget);
    expect(find.textContaining('Studio'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deploy-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-final-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('configurationRefusals')), findsOneWidget);
    expect(find.textContaining('Studio'), findsOneWidget);
  });

  testWidgets('a feature the target country does not offer is named in the '
      'preview, and only when the features entity is deployed (#2454)',
      (tester) async {
    await _pump(
      tester,
      targetCountry: 'US',
      flags: {WorkspaceFeature.recapitulativeStatement.name: true},
    );
    Future<void> preview() async {
      await _reach(tester, const ValueKey('deploy-preview'));
      await tester.tap(find.byKey(const ValueKey('deploy-preview')));
      await tester.pumpAndSettle();
    }

    await _reach(tester, const ValueKey('deploy-entity-services'));
    await tester.tap(find.byKey(const ValueKey('deploy-entity-services')));
    await tester.pumpAndSettle();
    await preview();
    expect(
      find.byKey(const ValueKey('deploy-preview-not-applicable')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('deployment-cancel')));
    await tester.pumpAndSettle();

    await _reach(tester, const ValueKey('deploy-entity-features'));
    await tester.tap(find.byKey(const ValueKey('deploy-entity-features')));
    await tester.pumpAndSettle();
    await preview();
    expect(
      find.byKey(const ValueKey('deploy-preview-not-applicable')),
      findsOneWidget,
    );
    expect(find.textContaining('US'), findsWidgets);
  });

  testWidgets('an admin on the dev may pull the prod in (deployToDev)',
      (tester) async {
    await _pump(tester, viewerOwner: false);
    expect(find.byKey(const ValueKey('deploy-not-allowed')), findsNothing);
    expect(find.text('Pull from Real…'), findsOneWidget);
  });

  testWidgets('on the prod, the dev-to-prod role pulls the dev into this '
      'production; the groups name configuration, master data and reports',
      (tester) async {
    final (_, deployment) = await _pump(tester, onDev: false);
    expect(find.byKey(const ValueKey('deploy-section-configuration')), findsOneWidget);
    expect(find.byKey(const ValueKey('deploy-section-master_data')), findsOneWidget);
    expect(find.byKey(const ValueKey('deploy-section-reports')), findsOneWidget);
    expect(find.text('Pull from Test…'), findsOneWidget);
    await _reach(tester, const ValueKey('deploy-entity-document_design'));
    await tester.tap(find.byKey(const ValueKey('deploy-entity-document_design')));
    await tester.pumpAndSettle();
    await _reach(tester, const ValueKey('deploy-preview'));
    await tester.tap(find.byKey(const ValueKey('deploy-preview')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-final-confirm')));
    await tester.pumpAndSettle();
    expect(deployment.deployed, hasLength(1));
    expect(deployment.deployed.single.to, 'ws-prod');
    expect(deployment.deployed.single.entities, ['document_design']);
  });

  testWidgets('an admin on the prod (no dev-to-prod role) cannot pull; the '
      'reason is on screen and the button stays off', (tester) async {
    await _pump(tester, onDev: false, viewerOwner: false);
    expect(find.byKey(const ValueKey('deploy-not-allowed')), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('deploy-preview')))
            .onPressed,
        isNull);
  });

  testWidgets('with the feature off the route bounces to settings',
      (tester) async {
    await _pump(tester, flags: const {'deployments': false});
    expect(find.byKey(const ValueKey('deploy-entity-vat')), findsNothing);
  });

  testWidgets('on a phone, eight entities in the preview: the list scrolls '
      'and the confirm stays on screen', (tester) async {
    final (_, deployment) = await _pump(tester, onDev: false);
    for (final key in ['floor_plan', 'tariffs', 'roles', 'features', 'document_design']) {
      await _reach(tester, ValueKey('deploy-entity-$key'));
      await tester.tap(find.byKey(ValueKey('deploy-entity-$key')));
      await tester.pumpAndSettle();
    }
    await tester.binding.setSurfaceSize(const Size(400, 560));
    await tester.pumpAndSettle();
    final list = find.descendant(
        of: find.byKey(const ValueKey('deploy-list')),
        matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('deploy-preview')), 200,
        scrollable: list.first);
    await _reach(tester, const ValueKey('deploy-preview'));
    await tester.tap(find.byKey(const ValueKey('deploy-preview')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deploy-preview-list')), findsOneWidget);
    final confirm = find.byKey(const ValueKey('deploy-confirm'));
    expect(confirm, findsOneWidget);
    expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(560));
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deploy-final-confirm')));
    await tester.pumpAndSettle();
    expect(deployment.deployed, hasLength(1));
    expect(deployment.deployed.single.entities.length, 8);
  });

  testWidgets('the journal reads in the space\'s clock, not in UTC (#2352)',
      (tester) async {
    // 16:00 UTC on a May day is 18:00 on the fixture space's clock
    // (Central European summer time).
    await _pump(tester, journal: [
      Deployment(
        id: 'dep-utc',
        fromWorkspaceId: 'ws-prod',
        toWorkspaceId: 'ws-1',
        direction: DeploymentDirection.prodToDev,
        entities: const ['services'],
        actorName: 'Ada',
        createdAt: DateTime.utc(2026, 5, 13, 16),
      ),
    ]);
    expect(find.textContaining('18:00'), findsOneWidget);
    expect(find.textContaining('2026-05-13 16:00'), findsNothing,
        reason: 'the raw ISO instant was printed before');
  });
}
