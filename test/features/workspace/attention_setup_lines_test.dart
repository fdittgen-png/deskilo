// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2867 — Attention's set-up lines read the setup guide's status when the
// guide is on: the steps its next milestone can take now, each opening its
// own screen. With the guide off they stay the readiness sections.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_readiness.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// The setup of a business that has [set] of the steps before its first goal
/// behind it, a booking, and has [reached] it or not.
SetupStatus _status({Set<String> set = const {}, bool reached = false}) => SetupStatus.fromJson({
  'first_goal': {
    'goal': 'place_booking',
    'steps': ['places', 'pricing'],
    'reached': reached,
  },
  'steps': [
    {
      'step': 'basics',
      'milestone': 'bookable',
      'required': true,
      'state': 'ready',
      'route': '/workspace-settings',
    },
    {
      'step': 'places',
      'milestone': 'bookable',
      'required': true,
      'state': set.contains('places') ? 'ready' : 'needs_configuration',
      'route': '/editor',
    },
    {
      'step': 'pricing',
      'milestone': 'money',
      'required': true,
      // the usual prices serve, and nobody has looked at them yet
      'state': 'ready',
      'value': set.contains('pricing') ? 'set' : 'usual',
      'route': '/setup/step/pricing',
    },
    {
      'step': 'invite',
      'milestone': 'bookable',
      'required': false,
      'state': 'needs_configuration',
      'route': '/workspace-code',
    },
  ],
  'milestones': [
    {
      'milestone': 'bookable',
      'applies': true,
      'required': 2,
      'ready': 1,
      'reached': false,
    },
  ],
});

const _sections = [
  ReadinessSection(
    area: ReadinessArea.resources,
    state: ReadinessState.needsConfiguration,
    required: true,
    route: '/editor',
  ),
];

Future<List<Attention>> _lines({
  required bool guide,
  SetupStatus? status,
  Workspace Function(Workspace)? shape,
}) async {
  final repo = FakeWorkspaceRepository.withWorkspace();
  if (shape != null) repo.workspaces[0] = shape(repo.workspaces[0]);
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(
        workspace: repo,
        localSetup: FakeLocalSetupRepository(
          status: status ?? _status(),
          readinessSections: _sections,
        ),
      ),
      enabledFeaturesSyncProvider.overrideWithValue({
        if (guide) WorkspaceFeature.setupGuide,
      }),
      // A configurer who may also open the settings, where the document
      // language is confirmed.
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.manageConfiguration,
        WorkspacePermission.workspaceSettings,
      }),
      testReadyWorkspaceContext(),
    ],
  );
  addTearDown(container.dispose);
  final keep = container.listen(attentionProvider, (_, _) {});
  addTearDown(keep.close);
  final all = await container.read(attentionProvider.future);
  return [
    for (final a in all)
      if (a.kind == AttentionKind.configuration &&
          a.action != AttentionAction.unblock)
        a,
  ];
}

void main() {
  test('with the guide on, the lines are the open steps before the first '
      'goal, two at most', () async {
    final lines = await _lines(guide: true);
    expect(
      [for (final l in lines) (l.action, l.subject, l.route)],
      [
        (AttentionAction.setUpStep, 'places', '/editor'),
        (AttentionAction.setUpStep, 'pricing', '/setup/step/pricing'),
      ],
      reason: 'basics and invite are open or done, and not before the goal',
    );
  });

  test('one of the two done leaves one line, both done none', () async {
    final one = await _lines(guide: true, status: _status(set: {'places'}));
    expect([for (final l in one) l.subject], ['pricing']);
    expect(await _lines(guide: true, status: _status(set: {'places', 'pricing'})), isEmpty);
  });

  test('once the goal is reached nothing is counted, whatever is open', () async {
    expect(await _lines(guide: true, status: _status(reached: true)), isEmpty);
  });

  test('with the guide off, the lines stay the readiness sections', () async {
    final lines = await _lines(guide: false);
    expect(
      [for (final l in lines) (l.action, l.route)],
      [(AttentionAction.setUp, '/editor')],
    );
  });

  // #3850 — a Swiss business's document language, given by the server
  // (0753), waits for a configurer; saving it confirms it. Never blocking.
  test('a business whose document language waits for confirmation gets a '
      'to-do, and none once confirmed', () async {
    List<AttentionAction> confirm(List<Attention> lines) => [
          for (final l in lines)
            if (l.action == AttentionAction.confirmLanguage) l.action,
        ];
    final waiting = await _lines(
      guide: false,
      shape: (w) => w.copyWith(
          countryCode: 'CH', defaultLocale: 'de', documentLanguageConfirmed: false),
    );
    expect(confirm(waiting), [AttentionAction.confirmLanguage]);
    final confirmed = await _lines(
      guide: false,
      shape: (w) => w.copyWith(countryCode: 'CH', defaultLocale: 'de'),
    );
    expect(confirm(confirmed), isEmpty);
    // A country with one shipped language has nothing to choose.
    final france = await _lines(
      guide: false,
      shape: (w) => w.copyWith(countryCode: 'FR', documentLanguageConfirmed: false),
    );
    expect(confirm(france), isEmpty);
  });
}
