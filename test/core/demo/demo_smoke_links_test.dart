// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The links the web build is tried with before it is published
// (tool/web/demo_links.json), held against the app: every business a link can
// name, every person who belongs to it, the name its pages say, and a page
// this person may open there. Asked of the real router, without the pages:
// the whole app once for each link takes more memory than a test may have.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/router_paths.dart';

/// One entry of the list.
typedef _Entry = ({String space, String business, String persona, String to});

/// The entry in [json].
_Entry _entry(Object? json) {
  final map = json! as Map<String, dynamic>;
  String word(String key) => map[key] as String;
  return (space: word('space'), business: word('business'), persona: word('persona'), to: word('to'));
}

/// The list the smoke reads.
final _file = jsonDecode(File('tool/web/demo_links.json').readAsStringSync()) as Map<String, dynamic>;

/// The businesses a link can name, by the word it uses: a business the link
/// does not know comes back as another one.
final Map<String, DemoSpaceKey> _named = {
  for (final key in DemoSpaceKey.values)
    if (DemoLink(workspaceId: key.id).toQuery() case final query
        when DemoLink.parse(query).workspaceId == key.id)
      query['space']!: key,
};

/// The businesses no link can name, on purpose: the house abroad is added
/// inside the Demo, and the twin is the main business's own copy.
const _notNamed = {DemoSpaceKey.house, DemoSpaceKey.twin};

/// The Demo as [persona] sees it, with the businesses that wait for a link.
DemoFixture _demoAs(DemoPersona persona) => DemoFixture.build()
  ..becomePersona(persona)
  ..revealStudio()
  ..revealPilates();

/// Lets a second pass: the person's rights in a business arrive in steps, and
/// the router asks for them.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  final links = [for (final link in _file['links'] as List) _entry(link)];
  final oldTab = _entry(_file['old_tab']);

  test('a link can name every business of the Demo but two', () {
    expect(_named.values.toSet(), DemoSpaceKey.values.toSet().difference(_notNamed));
  });

  test('the list has one link for each business and each person it has', () {
    final belongs = <String>{};
    for (final persona in DemoPersona.values) {
      // The wall tablet is a device: it shows its own locked page, whatever the link asks for.
      if (persona == DemoPersona.kiosk) continue;
      final listed = {for (final row in _demoAs(persona).workspaces.workspaces) row.id};
      for (final MapEntry(key: space, value: key) in _named.entries) {
        if (listed.contains(key.id)) belongs.add('$space/${persona.name}');
      }
    }
    final written = [for (final link in links) '${link.space}/${link.persona}'];
    expect(written, unorderedEquals(belongs));
  });

  for (final persona in DemoPersona.values) {
    final own = [
      for (final link in [...links, oldTab])
        if (link.persona == persona.name) link,
    ];
    if (own.isEmpty) continue;
    testWidgets('each page of the list opens for the persona ${persona.name}', (tester) async {
      final fixture = _demoAs(persona);
      final container = ProviderContainer(overrides: demoOverrides(fixture));
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      for (final link in own) {
        final reason = '${link.space}/${link.persona} at ${link.to}';
        final parsed = DemoLink.parse({'space': link.space, 'persona': link.persona, 'to': link.to});
        expect(parsed.to, link.to, reason: '$reason: a page the link accepts');
        expect(parsed.workspaceId, _named[link.space]?.id, reason: reason);
        final row = fixture.workspaces.workspaces.singleWhere((w) => w.id == parsed.workspaceId);
        expect(link.business, row.name, reason: reason);
        await container.read(activeWorkspaceIdProvider.future);
        await container.read(activeWorkspaceIdProvider.notifier).select(row.id);
        // Only now: read before the first business is known, it waits for a
        // clock that stands still while the test awaits.
        container.listen(myMemberProvider, (_, _) {});
        await _settle(tester);
        final router = container.read(routerProvider);
        await _settle(tester);
        expect(container.read(myMemberProvider).value?.workspaceId, row.id, reason: reason);
        expect(await resolveRoute((router: router, context: context), link.to), link.to, reason: '$reason: may open it');
      }
    });
  }
}
