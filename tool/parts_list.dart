// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5874 -- the parts of what DesKilo ships, from the lock files of the repository (tool/parts_list/).
//
//   dart tool/parts_list.dart list --commit <sha> --out <file> [--root .]
//     Writes the list in the form of CycloneDX. The release train keeps it.
//
//   dart tool/parts_list.dart ask --told <file> --news <file> --run "<text>" [--root .]
//     Asks the public database of weaknesses about the parts it knows. <told> holds the text of the issues written before, <news>
//     receives the text of the next one, and is not written when there is nothing new.
//
// Both print what goes on the page of the run. Exit 0: done. Exit 2: the database was not asked, which is never "nothing
// found". Exit 64: a usage error.
import 'dart:io';

import 'parts_list/components.dart';
import 'parts_list/locks.dart';
import 'parts_list/weaknesses.dart';

Future<void> main(List<String> args) async {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final root = option('root') ?? '.';
  switch (args.firstOrNull) {
    case 'list' when option('commit') != null && option('out') != null:
      final parts = readParts(root);
      final version = RegExp(
        r'^version: (\S+)',
        multiLine: true,
      ).firstMatch(File('$root/pubspec.yaml').readAsStringSync());
      File(option('out')!).writeAsStringSync(
        componentsOf(parts, version: version![1]!, commit: option('commit')!),
      );
      stdout.write(countsOf(parts));
    case 'ask'
        when option('told') != null &&
            option('news') != null &&
            option('run') != null:
      try {
        exitCode = await ask(
          readParts(root),
          aside: readSetAside(File('$root/$setAsidePath').readAsStringSync()),
          told: File(option('told')!).readAsStringSync(),
          run: option('run')!,
          today: DateTime.now().toUtc(),
          send: sendPatiently,
          page: stdout,
          news: File(option('news')!).writeAsStringSync,
        );
      } on FormatException catch (e) {
        stdout.write(notAskedPage(e.message));
        exitCode = notAsked;
      }
    default:
      stderr.writeln(
        'usage: dart tool/parts_list.dart list --commit <sha> --out <file>\n'
        '       dart tool/parts_list.dart ask --told <file> --news <file> --run "<text>"',
      );
      exitCode = 64;
  }
}
