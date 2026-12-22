// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1446 — a required status context that no job emits jams every pull
// request.
//
// `docs/ci/master-ruleset.json` holds the contexts master requires. GitHub
// matches a required context by its STRING, against the `name:` a workflow
// job publishes. So the two are one coupling with nothing holding it
// together: rename a job in `quality.yml` and the file goes on naming a
// context that never arrives, and every pull request waits for it.
//
// It deliberately does NOT read the live settings: that is the daily
// instance doctor's work (`scripts/branch_protection.sh verify`). What a
// test can prove offline is that the committed target is consistent, which
// is the half that breaks by accident.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The contexts the committed ruleset requires.
List<String> _targetChecks() {
  final ruleset =
      jsonDecode(File('docs/ci/master-ruleset.json').readAsStringSync())
          as Map<String, dynamic>;
  return [
    for (final rule in ruleset['rules'] as List)
      if ((rule as Map)['type'] == 'required_status_checks')
        for (final check
            in (rule['parameters'] as Map)['required_status_checks'] as List)
          (check as Map)['context'] as String,
  ];
}

/// Every `name:` a job in [workflow] publishes.
Set<String> _jobNames(String workflow) =>
    RegExp(r'^\s{4}name:\s*(.+?)\s*$', multiLine: true)
        .allMatches(File('.github/workflows/$workflow').readAsStringSync())
        .map((m) => m.group(1)!)
        .toSet();

void main() {
  test('the list this lint guards is still there and still has entries', () {
    expect(
      _targetChecks(),
      isNotEmpty,
      reason: 'an empty parse would make every assertion below vacuous',
    );
  });

  test('every required context is a job some workflow actually emits', () {
    final emitted = <String>{
      for (final file in filesWithExtension('.github/workflows', '.yml'))
        ..._jobNames(file.uri.pathSegments.last),
    };

    final missing = _targetChecks().where((c) => !emitted.contains(c)).toList();

    expect(
      missing,
      isEmpty,
      reason:
          'these contexts would be REQUIRED on master and no job '
          'publishes them:\n  ${missing.join('\n  ')}\n\n'
          'GitHub matches a required context by its exact string. A '
          'context nothing emits never reports, so every pull request '
          'waits for it forever. Rename the job and the ruleset in the '
          'same commit, or do not rename it.',
    );
  });

  test('the job that runs the suite is among them', () {
    expect(_targetChecks(), contains('analyze · l10n gate · test · coverage'));
  });

  test('the complete quality result is targeted, not just the code half', () {
    // #1446: the code job passing is not the run passing. On 2026-09-20
    // four pull requests merged with `quality · database` and
    // `quality · report` red, because only the first of the three was
    // ever applied. Dropping either from the target would make the gap
    // permanent by making it invisible.
    expect(
      _targetChecks(),
      containsAll(const ['quality · database', 'quality · report']),
      reason:
          'the database replay and the report that carries the '
          'complete table must be required, or a red one merges',
    );
  });

  test('the list stands in the ruleset file alone', () {
    // A second list in the script would be the one nobody updates.
    final sh = File('scripts/branch_protection.sh').readAsStringSync();
    expect(sh, contains('docs/ci/master-ruleset.json'));
    for (final context in _targetChecks()) {
      expect(sh, isNot(contains('"$context"')));
    }
  });

  test('master takes pull requests only, no force push and no deletion', () {
    final ruleset = File('docs/ci/master-ruleset.json').readAsStringSync();
    for (final type in ['pull_request', 'non_fast_forward', 'deletion']) {
      expect(ruleset, contains('"type": "$type"'));
    }
    expect(ruleset, contains('"refs/heads/master"'));
  });

  test('required contexts run after dependency failure; the database job '
      'respects cancellation (#1446 C2, #3318)', () {
    // A job with `needs:` needs an explicit status function to run after
    // dependency failure. Both always() and !cancelled() provide that.
    // The expensive database job must also stop on cancellation, or an
    // obsolete head blocks its replacement in the concurrency queue.
    // So a classify job that died would have skipped the database job,
    // and a database job that died would have skipped the report: the
    // two contexts meant to catch a failure would have vanished from
    // the pull request instead of going red.
    final source = File('.github/workflows/quality.yml').readAsStringSync();
    for (final context in _targetChecks()) {
      final job = RegExp(
        '^  [a-z_]+:\n(?:    .*\n)*?    name: ${RegExp.escape(context)}\n((?:    .*\n)*?)    steps:',
        multiLine: true,
      ).firstMatch(source);
      expect(job, isNotNull, reason: '$context is not a job of quality.yml');
      final header = job!.group(1)!;
      if (!header.contains('needs:')) continue;
      final guard = context == 'quality · database'
          ? r"if: ${{ !cancelled() && needs.tested.outputs.skip != 'true' }}"
          : "if: always() && needs.tested.outputs.skip != 'true'";
      expect(
        header,
        contains(guard),
        reason:
            '`$context` must run after dependency failure; only '
            'the expensive database job stops on cancellation.',
      );
    }
  });

  test('the check can fail — a context nothing emits is caught', () {
    // The guard on the guard: if the job-name parse silently returned
    // nothing, the test above would pass on an empty set and prove the
    // opposite of what it claims.
    final emitted = _jobNames('quality.yml');
    expect(
      emitted,
      contains('analyze · l10n gate · test · coverage'),
      reason:
          'the workflow parse found no job names, so the emptiness '
          'above would have been meaningless',
    );
    expect(emitted, isNot(contains('a context nobody emits')));
  });
}
