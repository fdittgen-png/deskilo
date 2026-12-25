// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2484 -- the registry's rows are declared once (tool/settings/seed.dart)
// and land in four places: the migration's seed block, the app's bundled
// registry, the compile-time defaults and the editor's labels. Pinned
// against the declaration, and the bundled registry is read back through
// the app's own parser so a row the app cannot read fails here.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/presentation/settings_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/settings/seed.dart';

void main() {
  test('the bundled registry is what the declaration writes, and the app parses it', () {
    final text = File('assets/instance/settings_registry.json').readAsStringSync();
    expect(text, settingRegistryJson(), reason: 'dart run tool/build_settings_seed.dart');
    final defs = [for (final r in jsonDecode(text) as List) SettingDefinition.fromJson(r)];
    expect(defs.map((d) => d.key), [for (final s in liveSettingSeeds) s.row.key]..sort());
  });

  test('every migration that creates rows carries exactly its block', () {
    for (final since in {for (final s in settingSeeds) s.since}) {
      final file = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .singleWhere((f) => f.path.endsWith('_$since.sql'));
      expect(settingSeedBlockOf(file.readAsStringSync()), settingSeedSql(since),
          reason: 'dart run tool/build_settings_seed.dart --migration ${file.path} --since $since');
    }
  });

  test('every migration that revises rows carries exactly its revision block (#5297)', () {
    for (final since in {for (final v in settingRevisions) v.since}) {
      final file = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .singleWhere((f) => f.path.endsWith('_$since.sql'));
      expect(settingRevisionBlockOf(file.readAsStringSync()), settingRevisionSql(since),
          reason: 'dart run tool/build_settings_seed.dart --migration ${file.path} --since $since');
    }
  });

  test('a revision names a seeded row and keeps its default among the choices (#5297)', () {
    for (final v in settingRevisions) {
      final row = settingSeeds.singleWhere((s) => s.row.key == v.key, orElse: () => throw StateError(v.key)).row;
      expect(row.choices, isNotNull, reason: '${v.key} has no choices to revise');
      expect(v.choices, contains(row.defaultValue), reason: v.key);
      expect(liveSettingSeeds.singleWhere((s) => s.row.key == v.key).row.choices,
          settingRevisions.lastWhere((r) => r.key == v.key).choices,
          reason: 'the registry reads the newest revision of ${v.key}');
    }
  });

  test('a setting opened later is locked in its seed, open in the registry, and opened by the migration it names', () {
    for (final e in openedSettings.entries) {
      final file = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .singleWhere((f) => f.path.endsWith('_${e.value.since}.sql'));
      expect(file.readAsStringSync(), contains(settingOpeningSql(e.key)), reason: file.path);
      expect(settingSeeds.singleWhere((s) => s.row.key == e.key).row.editable, isFalse, reason: e.key);
      expect(liveSettingSeeds.singleWhere((s) => s.row.key == e.key).row.editable, isTrue, reason: e.key);
    }
  });

  test('a retired setting is removed by the migration it names (#4514)', () {
    for (final e in retiredSettingKeys.entries) {
      final file = Directory('supabase/migrations').listSync().whereType<File>().singleWhere((f) => f.path.endsWith('_${e.value}.sql'));
      expect(file.readAsStringSync(), contains("delete from public.setting_definitions where key = '${e.key}'"), reason: file.path);
    }
  });

  test('the compile-time defaults are the declaration\'s', () {
    expect(File('lib/core/settings/setting_defaults.g.dart').readAsStringSync(),
        settingDefaultsDart());
    expect(SettingDefaults.dunningFirstAfterDays, 14);
  });

  test('every registered setting has a label, a group name and a unit name in English', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final s in liveSettingSeeds) {
      final r = s.row;
      expect(settingLabel(l10n, r.key), isNot(r.key), reason: '${r.key} needs an ARB label');
      expect(settingHint(l10n, r.key), isNotNull, reason: '${r.key} needs an ARB hint');
      expect(settingGroupLabel(l10n, r.group), isNot(r.group), reason: 'group ${r.group}');
      if (r.unit.isNotEmpty) {
        expect(settingUnitLabel(lookupAppLocalizations(const Locale('de')), r.unit), isNot(r.unit),
            reason: 'unit ${r.unit} needs a name');
      }
    }
  });
}
