// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1447 — which generators a change implicates, decided from the paths.
//
// Every generated tree in this repository has a drift gate, and the gate
// runs in CI. A generator forgotten locally therefore costs a full CI
// round trip to learn something the working tree already knew: that
// `lib/l10n/app_en.arb` lacks the string just added to a fragment, or
// that `assets/instance/bundle.json` is a migration behind. This maps
// an authoritative input to the generator that owns its output, so the
// round trip happens on the laptop instead.
//
// It is deliberately the same shape as `tool/ci_classify` and obeys the
// same rule: a path nobody recognises selects nothing here, because a
// preflight that ran every generator on every change would be ignored
// within a week. The drift gates remain the authority; this is the
// reminder.
//
// Bump [preflightVersion] whenever a rule changes.

const String preflightVersion = '6';

/// One generator, and why this change reached it.
class Step {
  const Step(this.command, this.owns, this.because);

  /// The command as a person would type it.
  final String command;

  /// What the command writes, for the message when it changes something.
  final String owns;

  /// The input that selected this step.
  final String because;

  @override
  bool operator ==(Object other) => other is Step && other.command == command;

  @override
  int get hashCode => command.hashCode;
}

/// Ordered so a generator that reads another's output runs after it:
/// the ARB aggregate is built before tool/build_l10n.dart reads it.
const List<({String command, String owns})> _order = [
  // First: the capability page fingerprints the generated siblings, so
  // they must be current before it is rendered (#1446 C5a).
  (command: _buildRunner, owns: '*.g.dart and *.freezed.dart'),
  (command: 'dart run tool/build_arb.dart', owns: 'lib/l10n/app_*.arb'),
  (command: 'dart run tool/build_l10n.dart', owns: 'lib/l10n/app_localizations*.dart'),
  (
    command: 'dart run tool/build_feature_registry_sql.dart',
    owns: 'the feature registry rows a new migration carries (never the function)',
  ),
  (
    command: 'dart run tool/build_process_catalogue.dart',
    owns: 'docs/design/process-catalogue.md',
  ),
  (
    command: 'dart run tool/build_process_labels.dart',
    owns: 'lib/features/workspace/presentation/process_names.dart',
  ),
  (
    command: 'dart run tool/build_builtin_templates.dart',
    owns: 'supabase/templates/*.json and variants/*.{json,md}',
  ),
  (
    command: 'dart run tool/build_mcp_contract.dart',
    owns: 'contracts/mcp/generated/*, lib/core/mcp/mcp_operations*.dart, _shared/mcp_contract.ts',
  ),
  (
    command: 'dart run tool/build_public_network_contract.dart',
    owns: 'contracts/public_network/generated/*, lib/core/public_network/public_network_operations.dart',
  ),
  (
    command: 'dart run tool/build_business_kinds.dart',
    owns: 'the profiles of the kinds the Demo reads, the countries with a till, and the kinds of activity',
  ),
  // The recorder names a control by its key, and by the message it shows.
  (
    command: 'dart run tool/recorder_vocabulary.dart',
    owns: 'the task recorder\'s ui_vocabulary.g.dart and ui_labels.g.dart',
  ),
  // The chapters make the wiki guides; the help and the site are compiled from those.
  (
    command: 'dart run tool/build_user_guide.dart',
    owns: 'docs/wiki: the user and setup guides',
  ),
  (command: 'dart run tool/build_help.dart', owns: 'assets/help/*.md'),
  (command: 'dart run tool/build_guide_site.dart', owns: 'web/guide/*.html'),
  (
    command: 'dart run tool/build_dk_codes.dart',
    owns: 'lib/core/codes/dk_code.dart',
  ),
  (
    command: 'dart run tool/record_applied_migrations.dart',
    owns: 'supabase/APPLIED.sha256',
  ),
  (
    command: 'dart run tool/build_instance.dart',
    owns: 'assets/instance/bundle.json',
  ),
  (command: 'dart run tool/l10n_audit.dart', owns: 'docs/testing/L10N_AUDIT.md'),
  (
    command: 'dart run tool/dependency_map.dart',
    owns: 'docs/design/APPLICATION_BOUNDARIES.md',
  ),
  (
    command: 'dart run tool/capability_evidence.dart',
    owns: 'docs/product/CAPABILITIES.md, capabilities.release.json and web/product_capabilities.js',
  ),
];

const String _buildRunner =
    'dart run build_runner build --delete-conflicting-outputs';

bool _isGenerated(String p) =>
    p.endsWith('.g.dart') || p.endsWith('.freezed.dart');

bool _isFeatureRegistry(String p) =>
    p == 'lib/features/workspace/domain/workspace_feature.dart';

bool _isProcessRegistry(String p) =>
    p == 'lib/features/workspace/domain/workspace_process.dart' ||
    // #1850 B — the catalogue prints each feature's assessment.
    p == 'lib/features/workspace/domain/feature_lifecycle.dart';

/// The generators [paths] implicate, in the order they must run.
///
/// A generated file appearing in [paths] selects nothing by itself: it is
/// the output, and the input that produced it is what decides. That keeps
/// `git add -A` after a generator run from selecting the same generator
/// again.
///
/// [generated] is the set of checked-in generator outputs (`git ls-files
/// -- '*.g.dart' '*.freezed.dart'`): a source whose sibling is in it owns
/// that sibling, and selects `build_runner` (#1446 C5a). The set is an
/// argument so the decision stays a pure function of paths.
List<Step> preflightSteps(
  Iterable<String> paths, {
  Set<String> generated = const {},
}) {
  final because = <String, String>{};
  void select(String command, String path) =>
      because.putIfAbsent(command, () => path);

  for (final p in paths) {
    // #1446 C5a — the provider hash and the freezed body are what
    // build_runner writes for THIS source; CI compares them to the commit.
    if (p.endsWith('.dart') && !_isGenerated(p)) {
      final stem = p.substring(0, p.length - '.dart'.length);
      if (generated.contains('$stem.g.dart') ||
          generated.contains('$stem.freezed.dart')) {
        select(_buildRunner, p);
      }
    }
    if (p.startsWith('lib/l10n/_fragments/')) {
      select('dart run tool/build_arb.dart', p);
      select('dart run tool/build_l10n.dart', p);
      select('dart run tool/recorder_vocabulary.dart', p);
    }
    if (_isFeatureRegistry(p)) {
      select('dart run tool/build_feature_registry_sql.dart', p);
      select('dart run tool/build_builtin_templates.dart', p);
    }
    if (_isProcessRegistry(p)) {
      select('dart run tool/build_process_catalogue.dart', p);
      select('dart run tool/build_process_labels.dart', p);
    }
    // #1609 — the operation contract renders into Dart, TypeScript, the
    // MCP tool list and an OpenAPI fragment; the TypeScript is an edge
    // function file, so the instance bundle follows it.
    if (p == 'contracts/mcp/operations.json' || p.startsWith('tool/mcp_contract/')) {
      select('dart run tool/build_mcp_contract.dart', p);
      select('dart run tool/build_instance.dart', p);
    }
    // #1847 — the public network contract renders into the external and
    // internal OpenAPI documents and the Dart adapter catalogue. The
    // shared field primitives feed both contracts.
    // #1847 B — the support matrix hashes its inputs and its evidence
    // (fixtures and the negotiation tests), so those select it too.
    if (p == 'contracts/public_network/operations.json' ||
        p == 'contracts/public_network/support.json' ||
        p.startsWith('tool/public_network_contract/') ||
        p.startsWith('test/fixtures/public_network/') ||
        p.startsWith('test/core/public_network/') ||
        p.contains('public_network_') && p.startsWith('supabase/tests/') ||
        p == 'test/features/directory/participant_negotiation_test.dart') {
      select('dart run tool/build_public_network_contract.dart', p);
    }
    if (p.startsWith('tool/contract_common/')) {
      select('dart run tool/build_mcp_contract.dart', p);
      select('dart run tool/build_public_network_contract.dart', p);
      select('dart run tool/build_instance.dart', p);
    }
    if (p.startsWith('docs/guide/') && p.endsWith('.md')) {
      select('dart run tool/build_user_guide.dart', p);
      select('dart run tool/build_help.dart', p);
      select('dart run tool/build_guide_site.dart', p);
    }
    if (p.startsWith('docs/wiki/')) {
      select('dart run tool/build_help.dart', p);
      select('dart run tool/build_guide_site.dart', p);
    }
    if (p.startsWith('supabase/migrations/') || (p.startsWith('supabase/functions/') && p.endsWith('.ts')) || p == 'tool/build_dk_codes.dart') {
      // a migration may raise a code the app reads by its constant (#4417)
      select('dart run tool/build_dk_codes.dart', p);
    }
    if (p.startsWith('supabase/migrations/') || p == 'tool/build_business_kinds.dart') {
      // a migration may change what a kind of business proposes, or where a till can be opened
      select('dart run tool/build_business_kinds.dart', p);
    }
    if (p.startsWith('supabase/migrations/')) {
      select('dart run tool/record_applied_migrations.dart', p);
      select('dart run tool/build_instance.dart', p);
    }
    // The instance bundle carries the edge functions and the seed too.
    if (p.startsWith('supabase/functions/') || p.startsWith('supabase/restore/')) {
      select('dart run tool/build_instance.dart', p);
    }
    // Any hand-written lib/ file can add a user-facing literal, or a key the
    // recorder names a control by.
    if (p.startsWith('lib/') &&
        p.endsWith('.dart') &&
        !p.startsWith('lib/l10n/') &&
        !p.endsWith('.g.dart') &&
        !p.endsWith('.freezed.dart')) {
      select('dart run tool/l10n_audit.dart', p);
      select('dart run tool/recorder_vocabulary.dart', p);
    }
    // The keys of what a running guide shows are in the vocabulary too.
    if (p.startsWith('packages/deskilo_task_guide_ui/lib/')) {
      select('dart run tool/recorder_vocabulary.dart', p);
    }
    // #2121 — a test file selects nothing: the test inventory is printed
    // (`dart run tool/test_inventory.dart`) and published by CI, never
    // committed, so there is no output for a new test to put out of date.
    // #1449 — the map counts imports and repository reads across
    // features, so any feature source can move it.
    if (p.startsWith('lib/features/') &&
        p.endsWith('.dart') &&
        !p.endsWith('.g.dart') &&
        !p.endsWith('.freezed.dart')) {
      select('dart run tool/dependency_map.dart', p);
    }
    // #1634 — the capability page fingerprints its components and cites
    // CI rows, so the manifest, a component, a script or the report's
    // manifest can each move it; its own outputs never do.
    if (p == 'docs/product/capabilities.json' ||
        p.startsWith('docs/product/evidence/') ||
        p == '.github/quality-manifest.psv' ||
        p.startsWith('scripts/') ||
        p.startsWith('supabase/functions/') ||
        (p.startsWith('lib/features/') || p.startsWith('lib/core/demo/')) &&
            !p.endsWith('.g.dart') &&
            !p.endsWith('.freezed.dart')) {
      select('dart run tool/capability_evidence.dart', p);
    }
  }

  return [
    for (final step in _order)
      if (because.containsKey(step.command))
        Step(step.command, step.owns, because[step.command]!),
  ];
}
