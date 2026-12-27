// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reads of the page go out before those of What needs you, although the shell around the page asks for the list first; and
// a page whose reads never answer does not hold the list back.
import 'dart:async';

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps a shell that holds the list and the menu's count around a page whose read never answers, opens the business, and
/// gives the order in which the two asked.
Future<List<String>> _order(WidgetTester tester, {required bool wired}) async {
  final asked = <String>[];
  final business = Completer<Workspace>();
  final pageRead = FutureProvider<void>((ref) {
    asked.add('page');
    return Completer<void>().future;
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (wired) attentionAfterThePage,
        currentWorkspaceProvider.overrideWith((ref) => business.future),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        attentionSourcesProvider.overrideWithValue([
          AttentionSource(
            id: 'one',
            lines: (ref) async {
              await currentWorkspaceId(ref);
              asked.add('list');
              return const [];
            },
          ),
        ]),
      ],
      child: Consumer(
        builder: (context, ref, page) {
          ref
            ..watch(shownAttentionProvider)
            ..watch(attentionMenuCountProvider);
          return page!;
        },
        child: Consumer(
          builder: (context, ref, _) {
            // as the Overview does: it reads once it knows the business
            if (ref.watch(currentWorkspaceProvider).value != null) ref.watch(pageRead);
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  await tester.pump();
  expect(asked, isEmpty);
  business.complete(
    const Workspace(
      id: 'ws-1',
      name: 'Space',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: '',
    ),
  );
  await tester.pump();
  await tester.pump();
  return asked;
}

void main() {
  testWidgets('the page asks first, and its unanswered read does not hold the list back', (tester) async {
    expect(await _order(tester, wired: true), ['page', 'list']);
  });

  testWidgets('without the wait the list would ask first', (tester) async {
    expect(await _order(tester, wired: false), ['list', 'page']);
  });
}
