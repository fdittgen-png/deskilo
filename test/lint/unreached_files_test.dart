// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5161 — no file of `lib/` that the app never reaches. The walk of
// imports, exports and parts from `lib/main.dart` (`tool/dead_code/
// reach.dart`) lists every file it does not reach; a file fails here unless
// the list below names who reads it. The list only shrinks, like the
// dead-code list: an entry the walk now reaches fails too.
//
//   dart run tool/dead_code.dart --reach
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/dead_code/scan.dart';

/// Path → who reads it, or the issue that wires it in or removes it.
const Map<String, String> _reviewed = {
  'lib/core/diagnostics/doctor_support.dart':
      'tool/instance/support_doctor.dart',
  'lib/core/instance/mcp_auth_checks.dart':
      'tool/instance/federation_hook.dart',
  'lib/core/instance/mcp_pilot.dart': 'tool/instance/mcp_activation.dart',
  'lib/core/instance/mcp_readiness.dart': 'tool/instance/mcp_activation.dart',
  'lib/core/instance/mcp_readiness_checks.dart':
      'tool/instance/mcp_collect.dart, tool/instance/mcp_activation.dart',
  'lib/core/instance/mcp_readiness_evidence.dart':
      'mcp_readiness_checks.dart, for the instance tools',
  'lib/core/instance/mcp_readiness_runtime.dart':
      'mcp_readiness_checks.dart, for the instance tools',
  // The reader of a file a person brings: its tests read it until the page that brings one stands.
  'lib/features/take_on/application/take_on_request_id.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/application/take_on_run.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/data/in_memory_take_on_repository.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/data/supabase_take_on_repository.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/data/take_on_refusals.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_batch.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_failure.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_repository.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_workbook.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/presentation/take_on_texts.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/providers/take_on_providers.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/read_take_on_file.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_file.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_kind.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_numbers.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_table.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/take_on/domain/take_on_words.dart':
      'its tests; #4492 wires in the page that brings a file',
  'lib/features/money/domain/accounting_coverage.dart':
      'tool/build_accounting_coverage.dart',
  'lib/features/money/domain/accounting_target_registry_sql.dart':
      'tool/build_accounting_targets_sql.dart (SQL generator)',
  'lib/features/money/domain/accounting_tax.dart':
      'its tests; #2365 wires in the accounting engine',
  'lib/features/money/domain/posting_preview.dart':
      'its tests; #2365 wires in the posting engine',
  'lib/features/money/domain/report_conformance.dart': 'tool/report.dart',
  'lib/features/money/domain/report_layout/pdf_geometry.dart':
      'tool/report.dart',
  'lib/features/money/domain/vat_declaration_build.dart':
      'its tests; #2357 wires in the VAT return',
  'lib/features/workspace/domain/feature_assessment_evidence.dart':
      'the feature lifecycle tests; #1850 the registry guard',
  'lib/features/workspace/domain/feature_registry_sql.dart':
      'tool/build_feature_registry_sql.dart (SQL generator)',
  'lib/features/workspace/domain/platform_default_reasons.dart':
      'tool/feature_audit.dart',
  'lib/features/workspace/domain/setup_level_catalogue.dart':
      'tool/build_setup_steps.dart',
  'lib/features/workspace/domain/template_feature_profile.dart':
      'tool/build_builtin_templates.dart',
  'lib/features/workspace/domain/template_field_registry.dart':
      'the template coverage lint',
  'lib/features/workspace/domain/template_field_registry_sql.dart':
      'tool/build_template_field_registry_sql.dart (SQL generator)',
  'lib/features/workspace/domain/workspace_export_sources.dart':
      'the workspace export coverage lint; #2861 the about sheet',
  'lib/features/workspace/domain/workspace_export_sources_money.dart':
      'workspace_export_sources.dart',
  'lib/features/workspace/domain/workspace_export_sources_sessions.dart':
      'workspace_export_sources.dart',
};

void main() {
  final unreached = scanUnreachedFiles(Directory.current.path);

  test('every file of lib/ is reached from lib/main.dart or reviewed', () {
    final fresh = [
      for (final path in unreached)
        if (!_reviewed.containsKey(path)) path,
    ];
    expect(
      fresh,
      isEmpty,
      reason:
          'nothing the app runs imports these: delete them, import them '
          'where they are used, or name who reads them in _reviewed:\n'
          '${fresh.join('\n')}',
    );
  });

  test('every reviewed file is still unreached — the list only shrinks', () {
    final stale = [
      for (final path in _reviewed.keys)
        if (!unreached.contains(path)) path,
    ];
    expect(
      stale,
      isEmpty,
      reason: 'reached now, or gone — remove the entry:\n${stale.join('\n')}',
    );
  });

  group('the walk', () {
    late Directory root;
    late List<String> found;

    void write(String path, String text) => File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);

    setUpAll(() {
      root = Directory.systemTemp.createTempSync('reach');
      write('pubspec.yaml', 'name: app\n');
      write('lib/main.dart', '''
// import 'commented.dart';
import 'package:app/a.dart';
import 'b.dart' if (dart.library.io) 'b_io.dart';
export 'src/c.dart';
part 'main.g.dart';
void main() {}
''');
      write('lib/main.g.dart', "part of 'main.dart';\n");
      write('lib/a.dart', "import '../lib/src/d.dart';\n");
      write('lib/b.dart', '');
      write('lib/b_io.dart', '');
      write('lib/src/c.dart', "import '../a.dart';\n");
      write('lib/src/d.dart', '');
      write('lib/commented.dart', '');
      // A page whose only declaration is private: the name scans miss it.
      write('lib/private_page.dart', '''
import 'package:flutter/widgets.dart';
class _Page extends StatelessWidget {
  const _Page();
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''');
      // Named only in a string of a test: still not reached.
      write('lib/string_only.dart', 'int stringOnly() => 1;\n');
      write('test/x_test.dart', "const path = 'lib/string_only.dart';\n");
      found = scanUnreachedFiles(root.path);
    });

    tearDownAll(() => root.deleteSync(recursive: true));

    test('lists exactly the files no directive reaches', () {
      expect(found, [
        'lib/commented.dart',
        'lib/private_page.dart',
        'lib/string_only.dart',
      ]);
    });

    test('reads every alternative of a conditional import, not part of', () {
      expect(
        directiveUris(
          "import 'b.dart' if (dart.library.io) 'b_io.dart';\n"
          "part of 'main.dart';\n",
        ),
        ['b.dart', 'b_io.dart'],
      );
    });
  });
}
