// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An operator takes a backup and brings it back with the words of the operations guide. The drill of the database job runs
// scripts/backup.py; a dump command written beside it is a second way that nothing runs, and the two part. So the guides name the
// script and hold no such command. The files are copied by the Supabase CLI, which takes a path it does not understand for another
// one and says nothing: the form of these lines is held here.
import 'dart:io';

import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _guide = 'docs/guides/OPERATIONS.md';

/// A command that writes a database to a file: that of the Supabase CLI, or a program of Postgres with an option, an address or a name.
final _dump = RegExp(
  r'''\bdb\s+dump\b|\bpg_(?:dump(?:all)?|basebackup)\b(?:\.exe)?`?\s+(?:-|["'$]|postgres(?:ql)?://|[\w.-]+\s*>)''',
);

/// The lines of [text] that hold a dump command, a command split over lines read as one.
List<String> dumpCommands(String text) => [
  for (final line in text.replaceAll(RegExp(r'\\\r?\n\s*'), ' ').split('\n'))
    if (_dump.hasMatch(line)) line.trim(),
];

/// The section of the [guide] under [heading], up to the next one of its level. A line with one sign is a comment in a code block.
String _section(String guide, String heading) {
  final level = heading.split(' ').first;
  final from = guide.indexOf('\n$heading\n');
  expect(from, isNonNegative, reason: 'the section "$heading" of $_guide moved');
  final rest = guide.substring(from + heading.length + 2);
  final end = rest.indexOf(RegExp('^#{2,${level.length}} ', multiLine: true));
  return end < 0 ? rest : rest.substring(0, end);
}

/// What each bucket takes, from the [migrations] in their order: the last one that names the kinds counts.
Map<String, List<String>> kindsOfBuckets(Iterable<String> migrations) => {
  for (final sql in migrations)
    for (final m in RegExp(r'(?:insert into|update) storage\.buckets\b[^;]*allowed_mime_types[^;]*;').allMatches(sql))
      for (final bucket in InstanceDoctor.expectedBuckets)
        if (m[0]!.contains("'$bucket'"))
          bucket: [for (final kind in RegExp(r"'(\w+/[\w.+-]+)'").allMatches(m[0]!)) kind[1]!],
};

/// The commands of a [section]: the lines inside its code blocks.
List<String> _commands(String section) => [
  for (final m in RegExp(r'^```\w*\n(.*?)^```', multiLine: true, dotAll: true).allMatches(section))
    for (final line in m[1]!.replaceAll(RegExp(r'\\\n\s*'), ' ').split('\n'))
      if (line.trim().isNotEmpty && !line.startsWith('#')) line.trim(),
];

void main() {
  final guide = File(_guide).readAsStringSync();

  test('no guide holds a dump command beside the script', () {
    final guides = [
      ...markdownFiles('docs'),
      ...markdownFiles('.', recursive: false),
      ...filesWithExtension('assets/help', '.md', recursive: true),
    ];
    expect(guides.map((f) => f.path), contains(_guide));
    expect({
      for (final f in guides)
        if (dumpCommands(f.readAsStringSync()) case final found when found.isNotEmpty) f.path: found,
    }, isEmpty, reason: 'say it with scripts/backup.py, which the restore drill runs');
  });

  test('a dump command is seen in each of its forms, and a sentence about the program is none', () {
    for (final command in [
      r'supabase db dump --db-url "$DB_URL" --file deskilo.sql',
      'npx supabase@2 db  dump --data-only',
      'supabase \\\n  db \\\n  dump',
      r'pg_dump "$DB_URL" > deskilo.sql',
      'pg_dump --format=custom deskilo',
      'pg_dump deskilo > deskilo.sql',
      'pg_dumpall -U postgres',
      'pg_dump postgresql://postgres@example.org/postgres',
      'pg_basebackup -D copy',
    ]) {
      expect(dumpCommands('Take it so:\n$command\n'), hasLength(1), reason: command);
    }
    expect(dumpCommands('It needs `pg_dump` 17 or newer, or Docker. The pg_dump of the machine may be older.'), isEmpty);
  });

  test('the guide takes the backup and brings it back with the script the drill runs', () {
    final script = RegExp(r'python3 -B (scripts/backup\.py) (out|in) \S+$');
    List<String> steps(String heading) => [
      for (final command in _commands(_section(guide, heading)))
        if (script.firstMatch(command) case final m?) m[2]!,
    ];
    expect(steps('## Backup'), ['out']);
    expect(steps('## Restore'), ['in']);
    expect(File('scripts/restore_check.sh').readAsStringSync(), allOf(contains(r'backup out '), contains(r'backup in ')));
  });

  test('the files of every bucket are copied out and brought back to the same place, as the kind the bucket takes', () {
    final copies = RegExp(r'supabase storage cp --experimental -r(?: --content-type (\S+))? --project-ref \S+ (\S+) (\S+)$');
    List<(String?, String, String)> places(String heading) {
      final commands = _commands(_section(guide, heading)).where((c) => c.contains('storage cp')).toList();
      return [
        for (final command in commands)
          if (copies.firstMatch(command) case final m?) (m[1], m[2]!, m[3]!) else fail('not a form that was tried: $command'),
      ];
    }

    final kinds = kindsOfBuckets(sqlFiles('supabase/migrations').map((f) => f.readAsStringSync()));
    expect(kinds.keys.toSet(), InstanceDoctor.expectedBuckets.toSet());
    expect(kinds['bank-statements'], ['application/octet-stream']);
    final out = places('## Backup');
    // With two slashes the name of the bucket counts as nothing, and every bucket is copied.
    expect(out.map((c) => c.$2).toSet(), {for (final bucket in InstanceDoctor.expectedBuckets) 'ss:///$bucket'});
    final folder = out.map((c) => c.$3).toSet().single;
    // The folder keeps its name at the other end, so it goes to the top and not into the bucket. The CLI guesses the kind of a file from
    // its content, and a statement is a text to it: a bucket that takes one kind only needs that kind said, or it refuses the file.
    expect(places('## Restore').toSet(), {
      for (final bucket in InstanceDoctor.expectedBuckets)
        (kinds[bucket]!.length == 1 ? kinds[bucket]!.single : null, '$folder/$bucket', 'ss:///'),
    });
  });

  test('a packed backup is opened before the folder goes, and unpacked before it is brought back', () {
    final packing = _commands(_section(guide, '## Backup')).where((c) => RegExp(r'\bage\b|^rm ').hasMatch(c)).toList();
    expect(packing, [
      matches(r'^tar -c -C ~/backups \S+ \| age -r .+ > ~/backups/\S+\.tar\.age$'),
      matches(r'^age -d -i \S+ ~/backups/\S+\.tar\.age \| tar -t$'),
      startsWith('rm -r ~/backups/'),
    ], reason: 'the archive goes beside the folder, never into the checkout');
    final restore = _commands(_section(guide, '## Restore'));
    final opened = restore.indexWhere((c) => RegExp(r'^age -d -i \S+ ~/backups/\S+\.tar\.age \| tar -x -C ~/backups$').hasMatch(c));
    expect(opened, isNonNegative);
    expect(opened, lessThan(restore.indexWhere((c) => c.contains('backup.py in '))));
  });

  test('the guide names every table that stays behind', () {
    final excluded = File('scripts/recovery/authority.py').readAsStringSync().split('EXCLUDED = [').last.split(']').first;
    final tables = [for (final m in RegExp(r"'([\w*]+)'").allMatches(excluded)) m[1]!];
    expect(tables, containsAll(['installation_identity', 'platform_access_log', 'workspace_mcp_*']));
    final table = _section(guide, '### What is in it, and what is not').split('\n').where((l) => l.startsWith('| ')).join('\n');
    expect([
      for (final name in tables)
        if (!table.contains('`$name`')) name,
    ], isEmpty, reason: 'say in the table what is missing after a restore, and who sets it anew');
  });
}
