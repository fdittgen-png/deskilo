// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stays out of a configuration is said before and after: for a file, for a deployment and for a business that was
// created from one.
import 'package:deskilo/core/demo/data/demo_configuration_fence.dart';
import 'package:deskilo/features/workspace/application/local_needs.dart';
import 'package:deskilo/features/workspace/application/workspace_backup_commands.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/creation_left_out.dart';
import 'package:deskilo/features/workspace/providers/workspace_import_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A server on which what a creation left out cannot be read.
class _Unreadable extends FakeWorkspaceRepository {
  @override
  Future<TemplateApplyResult> leftOutOf(String workspaceId) async => throw Exception('offline');
}

/// Records each configuration that arrives.
class _Recording extends InMemoryWorkspaceImport {
  final arrived = <Map<String, Object?>>[];

  @override
  Future<List<ConfigurationRefusal>> importConfiguration(String workspaceId, Map<String, Object?> configuration) {
    arrived.add(configuration);
    return super.importConfiguration(workspaceId, configuration);
  }
}

/// Shows a button that runs [act] with a ref, taps it and waits.
Future<void> _run(WidgetTester tester, Future<void> Function(BuildContext, WidgetRef) act,
    {FakeWorkspaceRepository? workspace, InMemoryWorkspaceImport? import}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(onPressed: () => act(context, ref), child: const Text('go')),
      ),
    ),
    overrides: [
      ...standardTestOverrides(workspace: workspace ?? FakeWorkspaceRepository()),
      if (import != null) workspaceImportRepositoryProvider.overrideWithValue(import),
    ],
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

/// Says what stayed out of a workspace created from [templateId], as the creation page does.
Future<void> _say(BuildContext context, WidgetRef ref, String? templateId) =>
    sayWhatStayedOut(context, whatStayedOut(ref, 'ws-new', templateId));

const _pass = ConfigurationRefusal(
    entity: 'passes', code: ConfigurationRefusalCode.currency, name: 'Ten classes', field: 'price');

/// A workspace that was created from a configuration and lacks [_pass].
FakeWorkspaceRepository _created() => FakeWorkspaceRepository()
  ..appliedTemplates.add((workspaceId: 'ws-new', templateId: 'tpl', groups: null))
  ..templateApplyResult = const TemplateApplyResult(refused: [_pass]);

void main() {
  test('the preview of a deployment reads the reason and the fields of each row', () {
    final diff = EntityDiff.fromJson(const {
      'key': 'price_rules', 'kind': 'master_data', 'added': 1,
      'items': [
        {'op': 'add', 'key': 'Studio', 'reason': 'unlinked', 'fields': ['place'], 'attention': true},
        {'op': 'add', 'key': 'Hall'},
        {'op': 'keep', 'key': 'Loft', 'reason': 'of_a_newer_server'},
      ],
    });
    expect([for (final l in diff.left) (l.name, l.code, l.field)], [
      ('Studio', ConfigurationRefusalCode.unlinked, 'place'),
      ('Loft', ConfigurationRefusalCode.unknown, ''),
    ]);
  });

  testWidgets('who creates a business from a configuration reads what stayed out', (tester) async {
    await _run(tester, (context, ref) => _say(context, ref, 'tpl'), workspace: _created());
    expect(find.byKey(const Key('configurationRefusals')), findsOneWidget);
    expect(find.textContaining('Ten classes'), findsOneWidget);
    expect(find.text('Open'), findsNothing, reason: 'the setup guide comes next');
  });

  testWidgets('a business without a configuration, and one the list cannot be read of, go on', (tester) async {
    await _run(tester, (context, ref) => _say(context, ref, null), workspace: _created());
    expect(find.byKey(const Key('configurationRefusals')), findsNothing);
    await _run(tester, (context, ref) => _say(context, ref, 'tpl'), workspace: _Unreadable());
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('configurationRefusals')), findsNothing);
  });

  testWidgets('the prices of places wait for the plan, and arrive alone after it', (tester) async {
    const file = <String, Object?>{
      'workspace': {'currency_code': 'EUR', 'country_code': 'FR', 'city': 'Lyon'},
      'tables': {
        'services': <Object?>[],
        'price_rule_lines': <Object?>[{'row_key': 'a', 'place': 'O:Ground/Room'}],
      },
    };
    final server = _Recording();
    await _run(tester, (context, ref) async {
      await importWorkspaceConfiguration(ref, 'ws-1', file);
      await importPlaceLists(ref, 'ws-1', file);
    }, import: server);
    expect(server.arrived.first['plan_follows'], true);
    expect(server.arrived.last, {
      'workspace': {'currency_code': 'EUR', 'country_code': 'FR'},
      'tables': {'price_rule_lines': [{'row_key': 'a', 'place': 'O:Ground/Room'}]},
    });
  });

  test('two rows of one name in a file: the first arrives, the second is a clash, and so says the preview', () async {
    Map<String, Object?> row(String key, String name) => {'row_key': key, 'name': name};
    final file = <String, Object?>{
      'tables': {'customer_groups': [row('a', 'Regulars'), row('b', 'regulars'), row('c', 'New')]},
    };
    final taken = withoutDemoClashes(file, const {});
    expect((taken.configuration['tables']! as Map)['customer_groups'], [row('a', 'Regulars'), row('c', 'New')]);
    expect([for (final r in taken.refused) (r.entity, r.code, r.name)],
        [('customer_groups', ConfigurationRefusalCode.clash, 'regulars')]);

    final server = InMemoryWorkspaceImport();
    expect(await server.previewConfiguration('ws-1', file), hasLength(1));
    expect(server.configurations, isEmpty, reason: 'a preview changes nothing');
    expect(await server.importConfiguration('ws-1', file), hasLength(1));
    expect(await server.importConfiguration('ws-1', file), hasLength(1), reason: 'the same row again is no clash');
  });
}
