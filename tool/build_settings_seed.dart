// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2484 -- writes the settings registry's offline copy and, given a
// migration, its seed block.
//
//   dart run tool/build_settings_seed.dart
//   dart run tool/build_settings_seed.dart --migration supabase/migrations/NNNN_settings_registry.sql --since settings_registry
//
// A migration that revises a seeded row's choices (#5297) carries a revision block instead; the same command writes it.
//
// `test/tool/settings_seed_test.dart` fails when either differs from what
// `tool/settings/seed.dart` declares.
import 'dart:io';

import 'settings/seed.dart';

void main(List<String> args) {
  final out = File('assets/instance/settings_registry.json')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(settingRegistryJson());
  stdout.writeln('wrote ${out.path}: ${liveSettingSeeds.length} setting(s)');
  File('lib/core/settings/setting_defaults.g.dart').writeAsStringSync(settingDefaultsDart());
  final i = args.indexOf('--migration');
  final j = args.indexOf('--since');
  if (i >= 0 && i + 1 < args.length && j >= 0 && j + 1 < args.length) {
    final file = File(args[i + 1]);
    final since = args[j + 1];
    var text = file.readAsStringSync();
    final seeds = text.contains(seedBegin), revisions = text.contains(revisionBegin);
    // a migration that only revises rows (#5297) carries a revision block and no seed block
    if (seeds || !revisions) text = withSettingSeed(text, since);
    if (revisions) text = withSettingRevision(text, since);
    file.writeAsStringSync(text);
    stdout.writeln('rewrote the generated blocks of ${file.path}');
  }
}
