// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in onboarding_flow_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../mock_providers.dart';
import '../which_me.dart';

/// The kinds of business as the server has them.
final Override kindsOfServer = businessKindsProvider.overrideWith((ref) async => [
      for (final (i, e) in businessKindProfiles.entries.indexed)
        BusinessKind(code: e.key, sortOrder: i, profile: e.value, profileVersion: 3, profileDigest: 'digest-${e.key}'),
    ]);

/// Opens the creation for a person without a workspace, whose device speaks [deviceLocale]. [draft] is what the device
/// kept of an earlier creation; [kinds] stands in for [kindsOfServer]. The server that gets what is created.
Future<FakeWorkspaceRepository> pumpWithoutWorkspace(
  WidgetTester tester, {
  Locale? deviceLocale,
  InMemoryCreationDraftStore? draft,
  Override? kinds,
  List<WorkspaceTemplate> templates = const [],
}) async {
  final repo = FakeWorkspaceRepository();
  repo.templates.addAll(templates);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: repo, deviceLocale: deviceLocale, creationDraft: draft),
        kinds ?? kindsOfServer,
        newMe(),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tapWayToAPlace(tester, 'create');
  return repo;
}

/// Presses the widget keyed [key], scrolled into view first.
Future<void> pressKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Presses "Next" until the last screen of the creation is shown, choosing [kind] where the kinds are asked, and [plan]
/// where the plans are. The titles of the screens passed, in their order, with the last one.
Future<List<String>> goToConfirm(WidgetTester tester, {String kind = 'coworking', String? plan}) async {
  await tester.pumpAndSettle();
  final passed = <String>[];
  while (find.byKey(const ValueKey('onboarding-create')).evaluate().isEmpty) {
    if (find.byKey(ValueKey('business-kind-$kind')).evaluate().isNotEmpty) {
      passed.add('kind');
      await pressKey(tester, 'business-kind-$kind');
    } else if (find.byKey(const ValueKey('onboarding-work')).evaluate().isNotEmpty) {
      passed.add('work');
    } else if (find.byKey(const ValueKey('onboarding-template-picker')).evaluate().isNotEmpty) {
      passed.add('plan');
      if (plan != null) await pressKey(tester, 'template-$plan');
    } else {
      passed.add(find.byKey(const ValueKey('onboarding-name')).evaluate().isNotEmpty ? 'name' : 'where');
    }
    if (passed.length > 6) fail('no way to the last screen: $passed');
    await pressKey(tester, 'wizard-next');
  }
  return passed..add('confirm');
}

/// From the name step to the confirmation, step by step, as a coworking space with the built-in plan chosen on the way.
Future<void> confirmWithTinyPlan(WidgetTester tester) => goToConfirm(tester, plan: 'tiny');
