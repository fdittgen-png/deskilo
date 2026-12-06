// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Settings › Devices in the Demo: the page acts for the Demo's open business, so its boards are listed (the front
// counter's till, the price tag and the seat display) and its owner is offered the board commands. Without the app's
// device scope in the Demo's own container the page saw no business and showed only "Connect a device".
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe extends ConsumerWidget {
  const _Probe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(deviceScopeProvider);
    final id = scope.workspaceId;
    final boards = id == null
        ? 'no business'
        : ref.watch(connectedTillBoardsProvider(id)).value?.length ?? 'loading';
    return Text(
      'owner=${scope.owner} boards=$boards',
      textDirection: TextDirection.ltr,
    );
  }
}

void main() {
  testWidgets(
    'the Demo devices page lists the Demo business boards to its owner',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: DemoWorkspace(child: MaterialApp(home: _Probe())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('owner=true boards=3'), findsOneWidget);
    },
  );
}
