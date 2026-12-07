// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4051 -- every link of the task walks (docs/testing/task-walks.md) opens what it names: a Demo space the link knows,
// a persona, and a screen the Demo may start on. A walk whose link silently starts somewhere else would measure the
// wrong screen.
import 'dart:io';

import 'package:deskilo/core/demo/demo_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every walk link opens its space, persona and screen', () {
    final doc = File('docs/testing/task-walks.md').readAsStringSync();
    final links = RegExp(r'\(https://fdittgen-png\.github\.io/deskilo/#/demo\?([^)\s]+)\)').allMatches(doc).toList();
    expect(links, hasLength(7), reason: 'one link per walk');
    for (final m in links) {
      final query = Uri.splitQueryString(m.group(1)!);
      final link = DemoLink.parse(query);
      expect(link.workspaceId, isNotNull, reason: m.group(1));
      expect(link.persona?.name, query['persona'], reason: m.group(1));
      expect(link.to, query['to'], reason: '${m.group(1)}: a screen the Demo may start on');
    }
  });
}
