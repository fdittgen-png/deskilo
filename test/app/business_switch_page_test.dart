// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Another business, chosen on a page that lies over the invoices, leaves that page open: the invoices below hear of the
// change and write nothing into the address.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../ux/experience_guards.dart';

void main() {
  testWidgets('the settings stay open over the invoices', (tester) async {
    final space = FakeWorkspaceRepository.withWorkspace(
      featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
    );
    space.workspaces.add(space.workspaces.single.copyWith(id: 'ws-2', name: 'The other house'));
    await pumpRoute(tester, '/money?face=invoices',
        size: const Size(1440, 900), overrides: standardTestOverrides(workspace: space));
    final context = tester.element(find.byType(Scaffold).last);
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    await container.read(activeWorkspaceIdProvider.notifier).select('ws-2');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(router.state.uri.toString(), '/settings');
    router.pop();
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/money?face=invoices');
    expect(tester.takeException(), isNull);
  });
}
