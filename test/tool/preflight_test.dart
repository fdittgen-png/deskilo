// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1447 — the preflight selects the generator that owns the output a
// change invalidates, and selects nothing for a change that invalidates
// nothing.
//
// Each case below is a round trip this session actually paid for: a new
// test file learned about its inventory from CI, a migration learned
// about the instance bundle from a lint, and a new widget literal
// learned about the localization audit from a pull request that had
// already been rebased twice.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/preflight/preflight.dart';

List<String> _commands(List<String> paths) =>
    preflightSteps(paths).map((s) => s.command).toList();

void main() {
  test('a new test file selects nothing — the inventory is generated, '
      'never committed (#2121)', () {
    expect(_commands(['test/features/money/refund_test.dart']), isEmpty);
  });

  test('a migration selects the kinds of business, the DK codes and the applied baseline, in that order', () {
    expect(_commands(['supabase/migrations/0248_example.sql']), [
      'dart run tool/build_business_kinds.dart',
      'dart run tool/build_dk_codes.dart',
      'dart run tool/record_applied_migrations.dart',
    ]);
  });

  test('nothing writes the file that sets up a server again: each build of the app makes it', () {
    for (final path in [
      'supabase/migrations/0248_example.sql',
      'supabase/functions/stripe-webhook/index.ts',
      'supabase/functions/exposure.json',
      'contracts/mcp/operations.json',
      'tool/contract_common/primitives.dart',
      'assets/instance/bundle.json',
    ]) {
      expect(_commands([path]).where((c) => c.contains('build_instance')), isEmpty, reason: path);
    }
  });

  test('a feature flag selects the SQL registry and the builtin templates',
      () {
    final commands =
        _commands(['lib/features/workspace/domain/workspace_feature.dart']);
    expect(commands, contains('dart run tool/build_feature_registry_sql.dart'));
    expect(commands, contains('dart run tool/build_builtin_templates.dart'));
  });

  test('an ARB fragment selects the aggregate before the localizations read it', () {
    final commands = _commands(['lib/l10n/_fragments/custom_roles_fr.arb']);
    expect(
      commands.indexOf('dart run tool/build_arb.dart'),
      lessThan(commands.indexOf('dart run tool/build_l10n.dart')),
    );
  });

  test('a wiki guide selects the help assets and the site it is compiled into', () {
    expect(_commands(['docs/wiki/User-Guide.md']), [
      'dart run tool/build_help.dart',
      'dart run tool/build_guide_site.dart',
    ]);
  });

  test('a chapter selects the wiki guide it belongs to, then what is compiled '
      'from that guide', () {
    expect(_commands(['docs/guide/user/03-booking.en.md']), [
      'dart run tool/build_user_guide.dart',
      'dart run tool/build_help.dart',
      'dart run tool/build_guide_site.dart',
    ]);
  });

  test('a key or a message can change the names the recorder knows', () {
    const recorder = 'dart run tool/recorder_vocabulary.dart';
    expect(_commands(['lib/core/ui/app_text_field.dart']), contains(recorder));
    // What a running guide shows lives in a package; its keys count too.
    expect(
      _commands(['packages/deskilo_task_guide_ui/lib/guide_pane.dart']),
      contains(recorder),
    );
    final arb = _commands(['lib/l10n/_fragments/custom_roles_fr.arb']);
    expect(
      arb.indexOf('dart run tool/build_arb.dart'),
      lessThan(arb.indexOf(recorder)),
      reason: 'the labels are read from the built ARB file',
    );
  });

  test('a hand-written lib file selects the localization audit', () {
    expect(
      _commands(['lib/features/plan/presentation/widgets/legend.dart']),
      contains('dart run tool/l10n_audit.dart'),
    );
  });

  test('a feature source selects the dependency map, which counts them', () {
    expect(
      _commands(['lib/features/money/presentation/widgets/a_sheet.dart']),
      contains('dart run tool/dependency_map.dart'),
    );
    expect(
      _commands(['lib/core/demo/demo_session.dart']),
      isNot(contains('dart run tool/dependency_map.dart')),
      reason: 'the map counts cross-FEATURE relationships',
    );
  });

  test('a generated output selects nothing by itself — otherwise running a '
      'generator would select it again forever', () {
    expect(_commands(['lib/l10n/app_fr.arb']), isEmpty);
    expect(_commands(['assets/help/en/user-guide.md']), isEmpty);
    expect(_commands(['docs/testing/TEST_INVENTORY.md']), isEmpty);
    expect(_commands(['docs/product/CAPABILITIES.md']), isEmpty);
    expect(_commands(['lib/features/money/domain/invoice.freezed.dart']),
        isEmpty);
  });

  test('the capability page follows its manifest, a component and a CI '
      'row, but not a test file (#1634)', () {
    const page = 'dart run tool/capability_evidence.dart';
    expect(_commands(['docs/product/capabilities.json']), [page]);
    expect(_commands(['supabase/functions/stripe-webhook/index.ts']), contains(page));
    expect(_commands(['.github/quality-manifest.psv']), [page]);
    expect(_commands(['lib/features/reservations/domain/seat.dart']), contains(page));
    expect(_commands(['test/features/reservations/one_place_test.dart']),
        isNot(contains(page)));
  });

  test('a source whose generated sibling is checked in selects build_runner '
      'FIRST — the capability page fingerprints that sibling (#1446 C5a)',
      () {
    const build = 'dart run build_runner build --delete-conflicting-outputs';
    const generated = {
      'lib/features/reservations/providers/reservation_providers.g.dart',
      'lib/features/money/domain/invoice.freezed.dart',
    };
    final commands = preflightSteps(
      ['lib/features/reservations/providers/reservation_providers.dart'],
      generated: generated,
    ).map((s) => s.command).toList();
    expect(commands.first, build);
    expect(commands, contains('dart run tool/capability_evidence.dart'));
    expect(
      preflightSteps(['lib/features/money/domain/invoice.dart'],
          generated: generated).map((s) => s.command),
      contains(build),
      reason: 'a freezed sibling counts too',
    );
    expect(
      preflightSteps(['lib/features/plan/presentation/widgets/legend.dart'],
          generated: generated).map((s) => s.command),
      isNot(contains(build)),
      reason: 'a source with no sibling does not pay for a build_runner run',
    );
    expect(
      preflightSteps([generated.first], generated: generated),
      isEmpty,
      reason: 'the sibling is an output and selects nothing',
    );
  });

  test('#1847 the public network catalogue selects its own generator; the '
      'shared field primitives select both contracts', () {
    expect(_commands(['contracts/public_network/operations.json']), [
      'dart run tool/build_public_network_contract.dart',
    ]);
    expect(
      _commands(['test/fixtures/public_network/descriptor_current.json']),
      ['dart run tool/build_public_network_contract.dart'],
      reason: 'a fixture is hashed into the support matrix',
    );
    expect(
      _commands(['tool/contract_common/primitives.dart']),
      containsAll([
        'dart run tool/build_mcp_contract.dart',
        'dart run tool/build_public_network_contract.dart',
      ]),
    );
  });

  test('a change that owns no generated tree selects nothing', () {
    expect(_commands(['.github/workflows/quality.yml']), isEmpty);
    expect(_commands(['README.md']), isEmpty);
  });

  test('every step says what it owns and which path selected it', () {
    final steps = preflightSteps([
      'lib/features/workspace/domain/workspace_process.dart',
      'test/lint/a_test.dart',
    ]);
    expect(steps, isNotEmpty);
    for (final s in steps) {
      expect(s.owns, isNotEmpty, reason: '${s.command} says nothing it owns');
      expect(s.because, isNotEmpty);
    }
    expect(
      steps.map((s) => s.because),
      contains('lib/features/workspace/domain/workspace_process.dart'),
    );
  });

  test('a step is selected once however many paths reach it', () {
    final commands = _commands([
      'lib/l10n/_fragments/a_en.arb',
      'lib/l10n/_fragments/a_fr.arb',
      'lib/l10n/_fragments/b_de.arb',
    ]);
    expect(commands, [
        'dart run tool/build_arb.dart',
        'dart run tool/build_l10n.dart',
        'dart run tool/recorder_vocabulary.dart',
      ]);
  });
}
