// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every part of a configuration the server can send has a name in the five languages: the list is read from the kept
// text of the server's own registry (`deployable_entities`), so a part added there without a name here fails. A part
// of a newer server is told as another part, and its key never stands on the page.
import 'dart:io';

import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/presentation/widgets/deployment_preview_task.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_deployment_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The keys of the server's registry, from the kept text of the function in force.
List<String> _serverParts() {
  final sql = File('supabase/schema/functions/deployable_entities.sql').readAsStringSync();
  return [for (final m in RegExp(r"jsonb_build_object\('key', '([a-z_]+)'").allMatches(sql)) m.group(1)!];
}

EntityDiff _changed(String key) => EntityDiff(key: key, kind: 'configuration', changed: 1);

void main() {
  test('the parts of the server are read, and each has a name of its own in every language', () {
    final parts = _serverParts();
    expect(parts, containsAll(['identity', 'number_sequences', 'lexicon', 'space_rental']), reason: 'the registry is read');
    for (final key in {...parts, for (final e in FakeDeploymentRepository.defaultRegistry) e.key}) {
      expect(DeploymentEntity.fromWire(key), isNot(DeploymentEntity.unknown), reason: 'give $key a DeploymentEntity and a name');
      for (final locale in AppLocalizations.supportedLocales) {
        final name = deploymentEntityName(lookupAppLocalizations(locale), key);
        expect(name.trim(), isNotEmpty, reason: '$key in $locale');
        expect(name, isNot(key), reason: '$key in $locale');
        expect(name, isNot(contains('_')), reason: '$key in $locale');
      }
    }
  });

  test('a part of a newer server is told in words, never by its key', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final name = deploymentEntityName(lookupAppLocalizations(locale), 'parking_future');
      expect(name.trim(), isNotEmpty);
      expect(name, isNot(contains('parking')), reason: '$locale');
    }
  });

  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    testWidgets('the preview names the numbering, the wording and a new part at ${size.width.toInt()} px', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: DeploymentPreviewTask(
            preview: DeploymentPreview(
              direction: DeploymentDirection.devToProd,
              entries: [for (final key in ['number_sequences', 'lexicon', 'parking_future']) _changed(key)],
            ),
            target: FakeWorkspaceRepository.withWorkspace().workspaces.first,
          ),
        ),
        size: size,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('_', findRichText: true), findsNothing, reason: 'a key has an underscore, a name has none');
      expect(find.textContaining('lexicon'), findsNothing);
      expect(find.textContaining('Number sequences'), findsOneWidget);
      expect(find.textContaining('Wording'), findsOneWidget);
    });
  }
}
