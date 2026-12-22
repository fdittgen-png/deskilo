// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1446 C2 — which validation a change REQUIRES, decided conservatively.
//
// The classifier selects work, never whether a run may report green:
// every required context still reports on every pull request. It starts
// from a positive list of paths known not to touch the database, and
// anything it does not recognise selects full validation. A file
// extension is not a dependency model — `docs/wiki/**` regenerates the
// help assets, `assets/instance/**` IS the schema, and a `.dart` file
// under `data/` changes an RPC contract — so the rules name directories,
// not suffixes.
//
// Bump [classifierVersion] whenever a rule changes: the version travels
// with every verdict, so a report can say which rules made it.
//
// v3 — a diff it cannot read completely (a record cut short, a status
// letter it does not know, a change list git could not write) selects
// everything, with the defect as the reason; before, the parser dropped
// the broken tail and classified what was left.

// v4 -- #2561 C2: the physical topology consumer (test/topology) runs in the
// database job, so the sources it exercises are database-relevant: the
// context, session, identity, settings and cache cores and the providers
// and adapters of the P profile and W reservation paths.

// v5 -- #2472 C2: the topology consumer also runs the new discussion's
// directory at P (test/topology/personal_directory_test.dart), so its
// providers select the database job like its adapter already did.

// v6 -- #3475: a changed Dart file under lib/, packages/ or test/ that is NOT
// in the transitive import closure of the Dart the database job runs (the
// topology consumers and the tools it invokes, read from quality.yml) cannot
// change what that job does, so it no longer selects the job by being outside
// the path list. The closure is a proof (tool/ci_classify/closure.dart): any
// doubt -- an entry point the job runs that is not named, an import the proof
// cannot follow, a file it cannot read -- selects the full run with the doubt
// as the reason. The path rules above it are unchanged and still win.

// v7 -- a dispatched queue run (train/* or check/*) scoped to the shards its
// change touches (tool/quality_scope.dart, the workflow's QUALITY_SCOPE) stands
// the database down when its scope leaves `database` out. That scope was
// computed from the queue item's diff by [classify] itself, read as a pull
// request; every other run, and a scope that cannot be read, keeps `required`.

// v8 -- the physical topology has a verdict of its own, `topology`. The jobs
// that only run SQL (`database`: replay, pgTAP, races, lifecycle drills) reach
// some thirty Dart files; the topology reaches seven hundred, and under one
// verdict a label or a provider ran forty minutes of SQL that could not see it.
// Each verdict now follows the closure of its own jobs. Two path rules became
// proofs with it: a Dart file under tool/ is decided by the closure (the jobs
// run two of them), and a file under test/ that is not Dart is independent,
// because nothing these jobs run reads one (pinned by
// test/tool/ci_classify_closure_test.dart over the real tree).

import '../quality_rows/scope.dart';
import 'closure.dart';

const String classifierVersion = '8';

/// Where a pull request's change came from, as the classifier sees it.
class ChangeSet {
  const ChangeSet({
    required this.paths,
    required this.baseKnown,
    required this.event,
    this.problem,
    this.closure,
  });

  /// #3475 -- the import closure of the Dart a group of database jobs runs,
  /// computed from the tree being validated; asked for only when a changed path
  /// needs it. Null means none is available (a unit test of the path rules):
  /// then no path is ever stood down by the closure.
  final DbClosure Function(DatabaseJobs jobs)? closure;

  /// Every changed path — a rename contributes both its names.
  final List<String> paths;

  /// The base commit was available, so [paths] is the complete diff.
  final bool baseKnown;

  /// Why [paths] cannot be trusted as the complete diff, or null when it
  /// can: a record cut short, a status the parser does not know, a
  /// change list git failed to write. Any problem selects everything.
  final String? problem;

  /// `pull_request`, `push`, `schedule`, `workflow_dispatch`.
  final String event;
}

class Verdict {
  // ignore: avoid_positional_boolean_parameters — #2389, an existing API; named when it next changes
  const Verdict(this.discipline, this.required, this.reason);
  final String discipline;
  final bool required;
  final String reason;
  String get psv =>
      '$discipline|${required ? 'required' : 'not_applicable'}|$reason|v$classifierVersion';
}

/// Sources the topology consumers (test/topology) run through real stacks. A path under them selects the topology job
/// even where its directory is otherwise listed as independent.
bool _topologyDependency(String path) {
  const prefixes = [
    'lib/core/session/',
    'lib/core/identity/',
    'lib/core/settings/',
    'lib/core/cache/',
    'lib/core/realtime/',
    'lib/features/me/',
    'lib/features/reservations/data/',
    'lib/features/reservations/providers/',
    'lib/features/workspace/providers/',
    'lib/features/auth/providers/',
    'lib/features/directory/providers/',
    'test/topology/',
  ];
  return prefixes.any(path.startsWith);
}

/// Paths whose change cannot affect the group [jobs] of database jobs (replay,
/// pgTAP, policy manifest, the two-session scripts, the Edge payment check; the
/// topology). Everything else can, until proven otherwise.
bool _independent(String path, DatabaseJobs jobs) {
  if (jobs == DatabaseJobs.topology && _topologyDependency(path)) return false;
  // Fixtures, goldens and the lint baselines: read by the suite, never by a
  // database job. Dart files under test/ are the closure's to decide.
  if (path.startsWith('test/') && !path.endsWith('.dart')) return true;
  const prefixes = [
    'docs/',
    'assets/help/',
    'assets/images/',
    'assets/fonts/',
    'lib/l10n/',
    'test/features/',
    'test/a11y/',
    'test/i18n/',
    'test/core/',
    'test/ux/',
    'test/helpers/',
    'test/app/',
    'web/',
    'android/',
    'ios/',
    'macos/',
    'windows/',
    'linux/',
  ];
  const files = ['README.md', 'CONTRIBUTING.md', 'LICENSE', 'CHANGELOG.md'];
  if (files.contains(path)) return true;
  if (prefixes.any(path.startsWith)) return true;
  // Widgets and screens, in any feature — never the repository adapters
  // (`data/`), the domain contracts SQL fixtures share, or the instance
  // tooling.
  if (path.startsWith('lib/features/') && path.contains('/presentation/')) {
    return true;
  }
  if (path.startsWith('lib/features/') && path.contains('/providers/')) {
    return true;
  }
  if (path.startsWith('lib/app/')) return true;
  if (path.startsWith('lib/core/') &&
      !path.startsWith('lib/core/instance/') &&
      !path.startsWith('lib/core/backend/')) {
    return true;
  }
  return false;
}

/// Paths that matter to the browser build.
///
/// `packages/` is there because a path dependency in `pubspec.yaml` is
/// runtime code like any other: `packages/deskilo_push` is imported and
/// instantiated by `lib/core/push/push_providers.dart`, so a `dart:io`
/// import added inside it breaks `flutter build web` and nothing else.
/// It is not reachable from `lib/`'s prefix, so it needed naming (#1446
/// R3).
bool _webRelevant(String path) =>
    path.startsWith('web/') ||
    path.startsWith('lib/') ||
    path.startsWith('assets/') ||
    path.startsWith('packages/') ||
    // a generator writes files the browser build bundles
    path.startsWith('tool/') ||
    path == 'pubspec.yaml' ||
    path == 'pubspec.lock' ||
    path == '.github/workflows/web.yml';

/// The closure of [jobs], where a failure of the proof itself is a doubt, not a
/// crash.
DbClosure _closureOf(
  DbClosure Function(DatabaseJobs jobs) compute,
  DatabaseJobs jobs,
) {
  try {
    return compute(jobs);
  } on Object catch (e) {
    return DbClosure(const {}, 'the closure computation failed: $e');
  }
}

/// Whether the import closure of [jobs] can decide [path]: a Dart source of the
/// app, its packages, its tools or its tests. The topology prefixes keep
/// selecting the topology either way (the hand-kept list of v5 stays a floor
/// under the proof).
bool _closureApplies(String path, DatabaseJobs jobs) =>
    path.endsWith('.dart') &&
    !(jobs == DatabaseJobs.topology && _topologyDependency(path)) &&
    (path.startsWith('lib/') ||
        path.startsWith('packages/') ||
        path.startsWith('tool/') ||
        path.startsWith('test/'));

/// The classifier's own inputs, the scripts and the dependencies: a change to
/// them selects everything. A Dart file elsewhere under tool/ does not, because
/// the closure knows which tools the database jobs run.
bool _selectsEverything(String path) =>
    path.startsWith('.github/') ||
    path.startsWith('tool/ci_classify') ||
    path.startsWith('tool/quality_') ||
    path.startsWith('scripts/') ||
    path == 'pubspec.yaml' ||
    path == 'pubspec.lock' ||
    (path.startsWith('tool/') && !path.endsWith('.dart'));

/// Every discipline [classify] decides, in the order of its verdicts.
const disciplines = ['database', 'topology', 'web'];

/// The same answer, required, for every discipline: the change cannot be read
/// or can reach anything.
List<Verdict> _everything(String why) => [
  for (final d in disciplines) Verdict(d, true, why),
];

/// Whether [change] can reach the group [jobs] of database jobs.
Verdict _databaseVerdict(ChangeSet change, DatabaseJobs jobs) {
  final name = jobs.discipline;
  var outside = 0;
  String? doubt;
  DbClosure? closure;
  final touching = <String>[];
  for (final p in change.paths) {
    // A Dart source the proof covers is decided by the proof, both ways: inside
    // the closure it selects the jobs even where the path list called it
    // independent (a provider or a core file the topology tests import), and
    // outside it they stand down even where the list knew nothing.
    if (_closureApplies(p, jobs) && change.closure != null) {
      closure ??= _closureOf(change.closure!, jobs);
      if (!closure.proven) {
        doubt ??= closure.problem;
        touching.add(p);
      } else if (closure.files.contains(p)) {
        touching.add(p);
      } else {
        outside++;
      }
      continue;
    }
    if (!_independent(p, jobs)) touching.add(p);
  }
  if (touching.isNotEmpty) {
    final why = '$name-relevant: ${touching.first}';
    return Verdict(
      name,
      true,
      doubt == null
          ? why
          : '$why (the import closure of the $name job could not be proven: $doubt)',
    );
  }
  final scoped = outside == 0
      ? ''
      : '; $outside outside the import closure of the $name job';
  return Verdict(
    name,
    false,
    'every changed path is independent of the $name (${change.paths.length} files, e.g. ${change.paths.first}$scoped)',
  );
}

List<Verdict> classify(ChangeSet change) {
  if (change.event != 'pull_request') {
    return _everything('not a pull request: ${change.event} runs everything');
  }
  if (!change.baseKnown) {
    return _everything('the base commit is unknown: the diff cannot be trusted');
  }
  if (change.problem != null) {
    return _everything('the diff is incomplete: ${change.problem}');
  }
  if (change.paths.isEmpty) {
    return _everything(
      'no changed path was reported: nothing proves independence',
    );
  }
  for (final path in change.paths.where(_selectsEverything)) {
    return _everything(
      'a workflow, script, generator or dependency changed: $path',
    );
  }
  final webTouching = change.paths.where(_webRelevant).toList();
  return [
    for (final jobs in DatabaseJobs.values) _databaseVerdict(change, jobs),
    if (webTouching.isEmpty)
      Verdict(
        'web',
        false,
        'no changed path reaches the browser build (e.g. ${change.paths.first})',
      )
    else
      Verdict('web', true, 'browser-relevant: ${webTouching.first}'),
  ];
}

/// [verdicts] under the run's [scope] (QUALITY_SCOPE: `full` on every run
/// but a dispatched train/* or check/* run). Only the database disciplines
/// follow it ([serverScopeIds]), and only from `required` to `not_applicable`
/// on a `workflow_dispatch`; an unreadable scope changes nothing.
List<Verdict> applyScope(
  List<Verdict> verdicts, {
  required String event,
  required String? scope,
}) {
  if (event != 'workflow_dispatch') return verdicts;
  final QualityScope parsed;
  try {
    parsed = QualityScope.parse(scope);
  } on FormatException {
    return verdicts;
  }
  return [
    for (final v in verdicts)
      if (serverScopeIds.contains(v.discipline) &&
          v.required &&
          !parsed.includes(v.discipline))
        Verdict(
          v.discipline,
          false,
          'the queue run is scoped to ${parsed.text}: its change does not '
          'reach the ${v.discipline} (tool/quality_scope.dart)',
        )
      else
        v,
  ];
}

/// What [pathsFromNameStatus] read: the paths, and the first defect that
/// makes the list untrustworthy, or null when every record was whole.
class ParsedDiff {
  const ParsedDiff(this.paths, this.problem);
  final List<String> paths;
  final String? problem;
}

/// Parses `git diff --name-status -z <base> <head>`: NUL-separated
/// records of status, path, and a second path for renames and copies.
/// Every path of a rename counts; a space in a name is not a separator.
///
/// A record cut short (a status with no path, a rename with one name) or
/// a status letter git does not emit is reported as a [ParsedDiff.problem]
/// instead of being dropped: a truncated change list must select
/// everything, not the part that survived.
ParsedDiff pathsFromNameStatus(String nulSeparated) {
  final fields = nulSeparated
      .split('\u0000')
      .where((f) => f.isNotEmpty)
      .toList();
  final paths = <String>[];
  var i = 0;
  while (i < fields.length) {
    final status = fields[i];
    if (!RegExp(r'^[ACDMRTUXB][0-9]*$').hasMatch(status)) {
      return ParsedDiff(
        paths,
        'record $i has status "$status", which git does not emit',
      );
    }
    final twoPaths = status.startsWith('R') || status.startsWith('C');
    final want = twoPaths ? 2 : 1;
    if (i + want >= fields.length) {
      return ParsedDiff(paths, 'record $i ($status) ends before its path');
    }
    paths.add(fields[i + 1]);
    if (twoPaths) paths.add(fields[i + 2]);
    i += 1 + want;
  }
  return ParsedDiff(paths, null);
}
