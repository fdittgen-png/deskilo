// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place a person taps to enter another business belongs to the one they leave: it may be gone as soon as the other
// one is chosen. They arrive where they wanted to go all the same.
import 'package:deskilo/app/shell/space_entry.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../features/me/me_app.dart' show twoSpaces;
import '../../helpers/mock_providers.dart';

/// The way into [id], shown only while another business is the active one.
class _WayIn extends ConsumerWidget {
  const _WayIn(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () => enterSpace(
      context, ref,
      ref.read(myWorkspacesProvider).requireValue.firstWhere((w) => w.id == id),
      recordLocation: '/record',
    ),
    child: const Text('Enter'),
  );
}

void main() {
  testWidgets('who enters a business arrives, though the button they tapped is gone', (tester) async {
    final spaces = twoSpaces();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final mine = ref.watch(myWorkspacesProvider).value ?? const [];
                final active = ref.watch(activeWorkspaceIdProvider).value;
                return mine.length < 2 || active == mine.last.id ? const Text('Gone') : _WayIn(mine.last.id);
              },
            ),
          ),
        ),
        GoRoute(path: '/record', builder: (_, _) => const Scaffold(body: Text('The record'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: spaces),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enter'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('The record'), findsOneWidget);
  });
}
