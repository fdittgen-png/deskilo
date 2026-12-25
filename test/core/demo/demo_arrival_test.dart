// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a visitor of the Demo arrives: at the page their link names, and, when
// they look through somebody else, in the business they were looking at.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// The container the Demo runs in now: another one after each change of person.
ProviderContainer _demo(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)), listen: false);

/// The address of the page a visitor sees.
String _address(WidgetTester tester) => _demo(tester).read(routerProvider).state.uri.path;

/// Opens the Demo as [persona], at [link] when a visitor came with one.
Future<DemoJourney> _open(WidgetTester tester, DemoPersona persona, {DemoLink? link}) async {
  tester.view
    ..physicalSize = const Size(800, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start(persona: persona);
  addTearDown(journey.dispose);
  if (link != null) journey.root.read(pendingDemoLinkProvider.notifier).hold(link);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()),
  );
  await tester.pumpAndSettle();
  return journey;
}

void main() {
  for (final (query, business) in const [
    ({'space': 'leipzig', 'persona': 'owner', 'to': '/reserve'}, 'Kontorhaus Plagwitz'),
    ({'persona': 'owner', 'to': '/reserve'}, 'Atelier du Marché'),
  ]) {
    testWidgets('a link to a page of $business opens this page, not the start page', (tester) async {
      await _open(tester, DemoPersona.owner, link: DemoLink.parse(query));
      expect(_demo(tester).read(currentWorkspaceProvider).value?.name, business);
      expect(_address(tester), '/reserve');
    });
  }

  testWidgets('who looks through a member stays in the business, though this member runs others', (tester) async {
    final journey = await _open(tester, DemoPersona.owner);
    _demo(tester).read(routerProvider).go('/reserve');
    await tester.pumpAndSettle();
    final before = _demo(tester).read(currentWorkspaceProvider).value?.id;

    journey.root.read(demoSessionControllerProvider.notifier).viewAs(DemoPersona.member);
    await tester.pumpAndSettle();

    expect(_demo(tester).read(currentWorkspaceProvider).value?.id, before);
    expect(_demo(tester).read(myMemberProvider).value?.id, DemoPersona.member.memberId);
    expect(_address(tester), '/reserve');
  });

  testWidgets('the pages of the Demo are laid out once: the first router is the one that stays', (tester) async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SizedBox()));
    final first = container.read(routerProvider);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(routerProvider), same(first));
  });
}
