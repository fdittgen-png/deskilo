// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A task is a window over the page for who hears the app as well: wherever it opens, it says "dialog" once, each of its
// words keeps a node of its own, and a press between them stays in it instead of closing it from behind.
import 'dart:async';
import 'dart:ui' show SemanticsHitTestBehavior, SemanticsRole;

import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The windows and sizes that bring each container of a task, by the key of that container.
const _shown = <String, (Size, TaskSize)>{
  'task-sheet': (Size(390, 844), TaskSize.standard),
  'task-page': (Size(390, 844), TaskSize.review),
  'task-dialog': (Size(1440, 900), TaskSize.short),
  'task-side-panel': (Size(1440, 900), TaskSize.standard),
};

void main() {
  for (final MapEntry(key: container, value: (window, size)) in _shown.entries) {
    testWidgets('$container: heard as one dialog, word by word, and a press inside it stays inside', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                showTask<void>(
                  context,
                  size: size,
                  builder: (_) => const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [Text('Delivery of 14 May'), Text('Everything arrived'), CloseButton()],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(ValueKey(container)), findsOne);
      final dialog = find.semantics.byPredicate((node) => node.role == SemanticsRole.dialog);
      expect(dialog, findsOne);
      expect(dialog.evaluate().single.label, isEmpty);
      expect(find.semantics.byLabel('Delivery of 14 May'), findsOne);
      expect(find.semantics.byLabel('Everything arrived'), findsOne);
      final kept = find.semantics.byPredicate(
        (node) => node.getSemanticsData().hitTestBehavior == SemanticsHitTestBehavior.opaque,
      );
      expect(kept, findsOne);
      final Rect(:width, :height) = kept.evaluate().single.rect;
      final shown = tester.getSize(find.byKey(ValueKey(container)));
      expect((width, height), container == 'task-dialog' ? isNot((shown.width, shown.height)) : (shown.width, shown.height));
      semantics.dispose();
    });
  }
}
