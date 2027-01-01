// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4952 -- a visitor starts the Demo straight in a kind of business: the
// entry offers each example, and picking one opens that space, as that
// persona, on that screen, without a URL or trying the roles one by one. The
// examples are ordinary links, so a shared link reaches the same place.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_recovery.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/presentation/demo_entry_sheet.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

typedef _Landed = ({DemoPersona? persona, String? space, String path});

/// Opens the Demo's explanation, picks [example] in it, and mounts the Demo
/// the way the app root does.
Future<_Landed> _pick(WidgetTester tester, DemoExample example) async {
  await tester.binding.setSurfaceSize(const Size(900, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final outer = ProviderContainer();
  addTearDown(outer.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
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
    ),
  );
  await tester.tap(find.byKey(const ValueKey('offer')));
  await tester.pumpAndSettle();
  final row = find.byKey(ValueKey('demo-example-${example.name}'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: outer,
      child: const DemoWorkspace(child: DeskiloApp()),
    ),
  );
  await tester.pumpAndSettle();
  final demo = ProviderScope.containerOf(
    tester.element(find.byType(DeskiloApp)),
  );
  return (
    persona: outer.read(demoSessionControllerProvider).persona,
    space: demo.read(currentWorkspaceProvider).value?.id,
    path: demo
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path,
  );
}

void main() {
  test(
    'every example is a link a visitor could share: it reads back as itself',
    () {
      for (final e in DemoExample.values) {
        final shared = DemoLink.parse(e.link.toQuery());
        expect(shared.persona, e.link.persona, reason: e.name);
        expect(shared.workspaceId, e.link.workspaceId, reason: e.name);
        expect(
          shared.to,
          e.link.to,
          reason: '${e.name}: its screen is one a link may open',
        );
      }
    },
  );

  test('a link to a screen the Demo does not offer starts at its default, '
      'never at that screen', () {
    final link = DemoLink.parse({
      'space': 'shop',
      'persona': 'member',
      'to': '/settings/danger',
    });
    expect(link.to, isNull);
    expect(
      link.workspaceId,
      isNotNull,
      reason: 'the rest of the link still applies',
    );
  });

  for (final e in DemoExample.values) {
    testWidgets(
      'picking "${e.name}" opens its space, as its persona, on its screen',
      (tester) async {
        final landed = await _pick(tester, e);
        expect(landed.persona, e.link.persona);
        expect(landed.space, e.link.workspaceId);
        expect(landed.path, e.link.to);
      },
    );
  }

  for (final width in [1440.0, 390.0]) {
    testWidgets('the entry page offers every example at ${width.toInt()} dp', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
          .read(routerProvider)
          .go('/demo');
      await tester.pumpAndSettle();
      for (final e in DemoExample.values) {
        expect(
          find.byKey(ValueKey('demo-example-${e.name}')),
          findsOneWidget,
          reason: e.name,
        );
      }
      expect(
        find.byKey(const Key('demo-entry-start')),
        findsOneWidget,
        reason: 'the plain start stays',
      );
      final more = find.text('More examples, by task');
      expect(more, findsOneWidget, reason: 'the folded line says what it holds');
      expect(find.text('Needs attention'), findsNothing);
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      final cases = demoRecoveryCases(AppLocalizationsEn());
      expect(
        find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('demo-recovery-'), skipOffstage: false),
        findsNWidgets(cases.length),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
