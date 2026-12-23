// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sheet with reads: all of them are asked at once, only what failed is asked again, and the form stays when a read
// behind it runs again.
import 'package:deskilo/core/ui/adaptive/read_task.dart';
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump_app.dart';

const _slow = Duration(seconds: 10);

void main() {
  testWidgets('the reads run together, only the failed one again, and the form stays', (tester) async {
    final calls = <String>[];
    var fails = true;
    Future<int> read(String name) async {
      calls.add(name);
      await Future<void>.delayed(_slow);
      if (name == 'second' && fails) throw StateError(name);
      return 7;
    }

    final first = FutureProvider<int>((ref) => read('first'), retry: (_, _) => null);
    final second = FutureProvider<int>((ref) => read('second'), retry: (_, _) => null);
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showReadTask<void>(
            context,
            size: TaskSize.standard,
            title: 'Deal',
            reads: [first, second],
            builder: (_, ref) => Text('sum ${ref.read(first).requireValue + ref.read(second).requireValue}'),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text('Deal'), findsOneWidget);
    expect(find.byType(ReadTaskWaiting), findsOneWidget);
    expect(calls, ['first', 'second'], reason: 'neither waits for the other');

    await tester.pump(_slow);
    await tester.pumpAndSettle();
    fails = false;
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pump();
    expect(calls, ['first', 'second', 'second']);
    await tester.pump(_slow);
    await tester.pumpAndSettle();
    expect(find.text('sum 14'), findsOneWidget);

    ProviderScope.containerOf(tester.element(find.text('Deal'))).invalidate(first);
    await tester.pump();
    expect(find.text('sum 14'), findsOneWidget, reason: 'what the person typed would go with the form');
    await tester.pump(_slow);
    await tester.pumpAndSettle();
  });
}
