// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5858 -- a rule holds wherever its code lives. Much of `packages/` once stood in `lib/`, and a rule that walks `lib/` alone
// stops at the move: a business date in the device's zone stood in the invoice model while the rule about it was green.
//
// So a rule that walks `lib/` or a folder of it walks the packages too (`appAndPackageFiles`, `packageLibRoots`), or stands in
// [_libOnly] with the reason why a package cannot have what it looks for. An entry that is no longer needed is refused.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart' show codeLines;

/// Why a rule ends at `lib/`. A package never imports the app, so it has none of these.
enum _Why {
  /// It is about the screens, or about what they are built from: the form kit, the notices, the help symbol, the
  /// translations.
  pages,

  /// It is about the table of routes, or about the navigation.
  routes,

  /// It is about providers and commands, or about the repositories and the registry of refreshes behind them.
  providers,

  /// It is about a folder of `lib/`: one feature, one layer, the Demo, or how `lib/` is divided.
  folder,
}

const _libOnly = <String, _Why>{
  'accounting_export_run_no_format_ids': _Why.folder,
  'arb_register': _Why.pages,
  'bank_page_texts': _Why.pages,
  'business_kind_literals': _Why.folder,
  'business_value': _Why.pages,
  'country_input': _Why.pages,
  'demo_fakes_ratchet': _Why.folder,
  'dependency_map': _Why.folder,
  'desk_places': _Why.routes,
  'export_reference_guard': _Why.folder,
  'feature_cycles': _Why.folder,
  'feature_shape': _Why.folder,
  'form_patterns': _Why.pages,
  'help_anchor': _Why.pages,
  'help_dot_title_budget': _Why.pages,
  'help_host_inventory': _Why.pages,
  'instance_doctor_words': _Why.folder,
  'kit_action_button_lint': _Why.pages,
  'label_value_joins': _Why.pages,
  'languages_on_demand': _Why.pages,
  'layering': _Why.folder,
  'line_unit_picker_only': _Why.folder,
  'mcp_operation_literals': _Why.folder,
  'me_presentation_neutral': _Why.folder,
  'me_tokens': _Why.folder,
  'me_wording': _Why.folder,
  'no_free_function_commands': _Why.providers,
  'own_write_refresh': _Why.providers,
  'own_write_tables': _Why.providers,
  'page_language': _Why.pages,
  'page_measure_declared': _Why.routes,
  'personal_money': _Why.pages,
  'picked_file_read': _Why.pages,
  'record_push': _Why.routes,
  'quantity_display': _Why.pages,
  'recorded_page_reads': _Why.pages,
  'recording_seam': _Why.providers,
  'refusal_codes': _Why.folder,
  'request_id_writes': _Why.providers,
  'reservation_refusal_boundary': _Why.folder,
  'route_reachability': _Why.routes,
  'routed_editor_leave_guard': _Why.routes,
  'row_key_budget': _Why.folder,
  'setup_routes': _Why.routes,
  'silent_rls_refusal': _Why.providers,
  'stock_exact_quantity': _Why.folder,
  'stock_presentation_ratchet': _Why.folder,
  'stock_typed_saves': _Why.folder,
  'task_surface_ratchet': _Why.pages,
  'test_business_words': _Why.pages,
};

/// The functions that walk a folder.
final _walk = RegExp(
  r'\b(?:handWrittenDartFiles|handWrittenDartFilesIn|filesUnder|filesWithExtension|directoryAt|Directory|listSync)\b',
);

/// `lib` or a folder in it, as a text of its own.
final _lib = RegExp(r'''(['"])lib(?:/[\w/]*)?\1''');

final _packages = RegExp(
  r'''\b(?:appAndPackageFiles|packageLibRoots)\(|['"]packages\b''',
);

/// Tests of the walks themselves, with walks of `lib/` as their samples.
const _aboutWalks = {'rules_read_packages_test.dart', 'lint_sources_test.dart'};

enum _Reads { neither, libAlone, packagesToo }

/// What the rule written in [code] walks.
_Reads _readsOf(String code) => _packages.hasMatch(code)
    ? _Reads.packagesToo
    : _walk.hasMatch(code) && _lib.hasMatch(code)
    ? _Reads.libAlone
    : _Reads.neither;

void main() {
  test('what a rule walks is read from its code', () {
    expect(
      _readsOf("for (final f in handWrittenDartFiles('lib')) {}"),
      _Reads.libAlone,
    );
    expect(
      _readsOf("const roots = ['lib/features'];\nfilesUnder(roots);"),
      _Reads.libAlone,
    );
    expect(
      _readsOf("handWrittenDartFilesIn(['lib', ...packageLibRoots()]);"),
      _Reads.packagesToo,
    );
    expect(
      _readsOf('appAndPackageFiles().where(counted);'),
      _Reads.packagesToo,
    );
    expect(
      _readsOf("const roots = ['lib', 'packages'];\nfilesUnder(roots);"),
      _Reads.packagesToo,
    );
    expect(
      _readsOf("File('lib/app/router.dart').readAsStringSync();"),
      _Reads.neither,
    );
    expect(_readsOf("filesUnder(['tool']);"), _Reads.neither);
  });

  final reads = {
    for (final f in handWrittenDartFiles('test/lint'))
      if (f.uri.pathSegments.last case final name
          when name.endsWith('_test.dart') && !_aboutWalks.contains(name))
        name.substring(0, name.length - '_test.dart'.length): _readsOf(
          codeLines(f).join('\n'),
        ),
  };

  test('a rule that walks lib/ walks the packages too, or says why not', () {
    expect(
      [
        for (final MapEntry(key: rule, value: what) in reads.entries)
          if (what == _Reads.libAlone && !_libOnly.containsKey(rule)) rule,
      ],
      isEmpty,
      reason:
          'walk appAndPackageFiles() instead of the files of lib/, or add ...packageLibRoots() (tool/lib_roots.dart) to its '
          'folders; a rule about something no package can have stands in _libOnly with its reason',
    );
  });

  test('every rule that ends at lib/ still does', () {
    expect(
      [
        for (final rule in _libOnly.keys)
          if (reads[rule] != _Reads.libAlone) rule,
      ],
      isEmpty,
      reason:
          'it is gone, or walks the packages by now: take it out of _libOnly',
    );
  });
}
