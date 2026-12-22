// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton of the Demo, opened the way a visitor picks its example, seen by its owner Ada.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/presentation/demo_entry_sheet.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Demo that a visitor enters through the studio's example, kept by the container it returns.
Future<ProviderContainer> enterDemoStudio(WidgetTester tester) async {
  final outer = ProviderContainer();
  addTearDown(outer.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: outer,
    child: MaterialApp(
      home: Consumer(
        builder: (context, ref, _) => TextButton(
          key: const ValueKey('offer'),
          onPressed: () => offerDemoEntry(context, ref),
          child: const SizedBox.square(dimension: 48),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('offer')));
  await tester.pumpAndSettle();
  final example = find.byKey(ValueKey('demo-example-${DemoExample.studio.name}'));
  await tester.ensureVisible(example);
  await tester.pumpAndSettle();
  await tester.tap(example);
  await tester.pumpAndSettle();
  return outer;
}

/// The app over the Demo of [outer], and the container its screens read.
Future<ProviderContainer> pumpDemoStudio(WidgetTester tester, ProviderContainer outer, {String? location}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(container: outer, child: const DemoWorkspace(child: DeskiloApp())),
  );
  await tester.pumpAndSettle();
  final demo = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  if (location != null) {
    demo.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }
  return demo;
}
