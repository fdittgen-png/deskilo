// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every way out of DesKilo stands on docs/domain/WAYS_OUT.md with how it
// recovers. The database's functions, the server's functions and the tables of
// attempts are read as they are now; whatever calls out and stands in no row
// fails here, and so does a row about something that is gone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'export_schema.dart';
import 'lint_sources.dart';
import 'ways_out.dart';

/// The name of the file at [path], without its ending.
String _stem(String path) => path.split('/').last.split('.').first;

/// The repository's own sources.
WaysOutSources _repository() {
  const server = 'supabase/functions/';
  final database = {
    for (final f in sqlFiles('supabase/schema/functions'))
      _stem(f.path): f.readAsStringSync(),
  };
  return WaysOutSources(
    databaseFunctions: database,
    serverFiles: {
      for (final f in filesWithExtension(server, '.ts', recursive: true))
        if (!f.path.endsWith('_test.ts') && !f.path.contains('node_modules'))
          f.path.substring(server.length): f.readAsStringSync(),
    },
    contract: File('assets/instance/contract.txt').readAsStringSync(),
    columns: {
      for (final t in replaySchema().values) t.name: t.columns,
    },
    jobs: {
      for (final m in RegExp(
        r"'(deskilo-[a-z-]+)'",
      ).allMatches(database['scheduled_jobs'] ?? ''))
        m.group(1)!,
    },
    appFiles: {for (final f in handWrittenDartFiles('lib')) f.path},
  );
}

void main() {
  final file = File(waysOutPage);
  final page = file.existsSync() ? file.readAsStringSync() : '';
  final sources = _repository();

  test('every way out stands on the page, and every name on it exists', () {
    final problems = waysOutProblems(page, sources);
    expect(problems, isEmpty, reason: problems.join('\n'));
    expect(waysOutRows(page), isNotEmpty);
  });

  group('something made up is named:', () {
    /// The problems [made] has that the repository does not.
    Iterable<String> fresh(WaysOutSources made, [String? other]) {
      final known = waysOutProblems(page, sources).toSet();
      return waysOutProblems(
        other ?? page,
        made,
      ).where((p) => !known.contains(p));
    }

    test('a database function that calls out', () {
      final made = sources.plus(
        databaseFunctions: {
          'parcel_label_tick': "perform net.http_post(url := 'https://x');",
          'parcel_label_quiet': '-- no net.http_post( here\nselect 1;',
        },
      );
      expect(fresh(made), [
        allOf(contains('parcel_label_tick()'), contains(waysOutPage)),
      ]);
    });

    test('a server function that calls out itself', () {
      final made = sources.plus(
        serverFiles: {
          'parcel-label/index.ts': 'const r = await fetch("https://x");',
          'parcel-quiet/index.ts':
              '// a fetch( in a comment\ntype F = typeof fetch;',
        },
      );
      expect(fresh(made), [
        allOf(contains('server function parcel-label '), contains(waysOutPage)),
      ]);
    });

    test('a server function that calls out through what it imports', () {
      final made = sources.plus(
        serverFiles: {
          'parcel-label/index.ts': 'import { ask } from "./ask.ts";',
          'parcel-label/ask.ts': 'export { go } from "../_shared/parcel.ts";',
          '_shared/parcel.ts': 'export const go = (f = fetch) => f("x");',
          'parcel-quiet/index.ts':
              'import type { Go } from "../_shared/parcel.ts";',
        },
      );
      expect(fresh(made), [contains('server function parcel-label ')]);
    });

    test('a server function that sends mail', () {
      final made = sources.plus(
        serverFiles: {'parcel-mail/index.ts': 'import m from "npm:nodemailer";'},
      );
      expect(fresh(made), [contains('server function parcel-mail ')]);
    });

    test('a table with an unknown outcome', () {
      final made = sources.plus(
        contract:
            "constraint parcel_labels.parcel_labels_state_check CHECK ((state = "
            "ANY (ARRAY['sent'::text, 'unknown'::text])))",
      );
      expect(fresh(made), [
        allOf(contains('table parcel_labels '), contains(waysOutPage)),
      ]);
    });

    test('a table with attempts of sending', () {
      final made = sources.plus(
        columns: {
          'parcel_labels': {'id', 'next_attempt_at'},
        },
      );
      expect(fresh(made), [contains('table parcel_labels ')]);
    });

    test('a row about things that are gone', () {
      const row = '| Way out |\n|---|\n| Parcel labels | a label | '
          '`parcel_gone_tick()`, `parcel-gone` | `parcel_gone`, `business_outbox.gone` '
          '| nothing | the job `deskilo-gone` | nothing | nobody | none |';
      expect(
        fresh(sources, row).where((p) => p.contains('"Parcel labels"')),
        unorderedEquals([
          contains('database function parcel_gone_tick()'),
          contains('server function parcel-gone,'),
          contains('table parcel_gone,'),
          contains('column business_outbox.gone,'),
          contains('job deskilo-gone,'),
        ]),
      );
    });

    test('a row with a cell too few', () {
      expect(
        () => waysOutRows('| Way out |\n|---|\n| Parcel labels | a label |'),
        throwsFormatException,
      );
    });
  });
}
