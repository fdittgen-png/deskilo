// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every switch says what it does when it is off, and what it says is true: each entry of the manifest has one line in
// lib/features/workspace/domain/feature_when_off.dart, a function named there as refusing asks for this very switch,
// and a switch no page and no function asks for cannot be there. The last group proves the rules on invented input.
import 'dart:io';

import 'package:deskilo/features/workspace/domain/feature_when_off.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_when_off_copy.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The functions of the server that ask for a switch on behalf of the one a person calls, each group with its reason. A
/// helper is written here before a line of the table may lean on it.
const _helpers = <({String reason, Set<String> names})>[
  (reason: 'finds who may act, and refuses there when the switch is off, before anything is written', names: {
    'absence_caller', 'accounting_connector_actor', 'asset_actor', 'bank_import_actor', 'book_actor',
    'book_write_gate', 'counter_actor', 'counter_dsfinvk_exporter', 'counter_finance_actor', 'counter_offline_actor',
    'counter_till_actor', 'counter_till_or_finance_actor', 'customer_contacts_write_guard', 'customer_order_actor',
    'customer_quote_actor', 'einvoice_delivery_open_to_file', 'einvoice_inbox_take', 'einvoice_require_own_account', 'employment_writer',
    'expense_vat_payload', 'hmrc_actor', 'item_composition_actor', 'item_group_actor', 'kpi_overview_scope', 'lease_actor',
    'organisation_feature_check', 'place_feedback_member', 'project_milestones_on', 'purchase_order_actor', 'require_session_figures',
    'require_session_sales', 'retention_hold_writer', 'room_actor', 'service_fulfilment_actor', 'session_fee_actor',
    'session_note_session', 'session_notice_chooser', 'session_timetable_guard', 'space_rental_customer_check',
    'space_rental_gate', 'stock_blind_actor', 'stock_config_actor', 'stock_cycle_actor', 'stock_hu_require', 'stock_ops_actor',
    'stock_receiving_actor', 'stock_tag_actor', 'supplier_contacts_need_suppliers', 'take_on_function_guard',
    'take_on_guard', 'till_bill_entry', 'till_terminal_owner', 'valuation_actor',
  }),
  (reason: 'does the whole work for a newer version or a sibling, and refuses in its place', names: {
    'admin_create_reservation_for', 'counter_receipt_draft_v1', 'counter_receipt_finalize_v1', 'create_series',
    'issue_standalone_invoice_v1', 'preview_standalone_invoice_v1', 'save_customer_order_draft_core', 'save_stock_item_v1',
    'session_entitlement_product_for_sale', 'session_entitlement_sell_core', 'session_room_reserve_core',
    'set_workspace_field', 'space_rental_book_v2', 'standalone_invoice_goods_post', 'stock_count_record_core',
    'stock_cycle_count_line_v1', 'stock_take_out',
  }),
  (reason: 'answers yes or no for the switch, or with the reason for a no, and the function that asks it refuses on no', names: {
    'customer_item_codes_on', 'invoice_issuing_enabled', 'level_booking_enabled', 'project_own_work_closed',
    'resource_kind_enabled', 'workspace_clock_refusal',
  }),
];

/// The ways a function of the server asks for a switch by its key.
const _asksBy =
    'feature_effective|feature_effective_in|feature_operation_allowed|capability_admits|command_actor|'
    'require_overview_functions|require_feature';

/// The files that list, name or propose the switches: a mention there is no gate.
final _registry = RegExp(
  r'(^lib/l10n/|^lib/core/demo/(seed|data)/|\.g\.dart$|\.freezed\.dart$|workspace/domain/(levels/|setup_|business_|template_|feature_|'
  r'workspace_feature|workspace_process|platform_default|installation_features)|/feature_(copy|names|lifecycle|when_off)|/search_words|'
  r'widgets/(feature|setup)_|enabled_feature_keys)',
);

/// The text of every function of the server by its name, without comments; versions of one name are joined.
Map<String, String> _serverFunctions() {
  final name = RegExp(r'FUNCTION\s+(?:\w+\.)?"?(\w+)"?\(');
  final out = <String, String>{};
  for (final file in sqlFiles('supabase/schema/functions')) {
    final sql = file.readAsStringSync().replaceAll(RegExp('--[^\n]*'), '');
    for (final part in sql.split('CREATE OR REPLACE ')) {
      final found = name.firstMatch(part)?.group(1);
      if (found != null) out[found] = '${out[found] ?? ''}$part';
    }
  }
  return out;
}

/// Whether [function] asks for the switch [key]: in its own text, or through one of [helpers] it calls.
bool _asksFor(String function, String key, Map<String, String> functions, Set<String> helpers, [Set<String>? seen]) {
  final text = functions[function];
  final been = seen ?? {};
  if (text == null || !been.add(function)) return false;
  if (RegExp("\\b(?:$_asksBy)\\s*\\([^;]*?'$key'").hasMatch(text)) return true;
  return helpers.any(
    (h) => text.contains(RegExp('\\b$h\\s*\\(')) && _asksFor(h, key, functions, helpers, been),
  );
}

/// What is wrong with [text] as the line of the switch [name], or null.
String? _textFault(String name, String text) {
  List<String> words(String s) => RegExp('[a-z0-9]+').allMatches(s.toLowerCase()).map((m) => m.group(0)!).toList();
  final said = words(text);
  if (said.length < 3) return 'fewer than three words';
  final own = words(name.replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m.group(0)}'));
  const small = {'the', 'a', 'an', 'of', 'is', 'and', 'feature', 'switch', 'function', 'hidden', 'off', 'gone', 'goes'};
  if (said.every((w) => small.contains(w) || own.contains(w))) return 'only the name of the switch again';
  return null;
}

/// The switches of [keys] that a file of the app asks for, by the enum or by a constant that holds the key.
Set<String> _askedInApp(Set<String> keys, Map<String, String> sources) {
  final constant = RegExp(r"const\s+(?:String\s+)?(\w+)\s*=\s*'(\w+)'");
  final byConstant = <String, String>{
    for (final text in sources.values)
      for (final m in constant.allMatches(text))
        if (keys.contains(m.group(2))) m.group(1)!: m.group(2)!,
  };
  final word = RegExp(r'WorkspaceFeature\s*\.\s*(\w+)|\b(\w+)\b');
  final asked = <String>{};
  for (final MapEntry(key: path, value: text) in sources.entries) {
    if (_registry.hasMatch(path)) continue;
    final body = text.replaceAll(constant, '').replaceAll(RegExp(r'^(import|export|\s*//)[^\n]*', multiLine: true), '');
    for (final m in word.allMatches(body)) {
      final key = m.group(1) ?? byConstant[m.group(2)];
      if (key != null) asked.add(key);
    }
  }
  return asked.intersection(keys);
}

/// The switches for which the walk through the app saw nothing go.
Set<String> _nothingSeen() {
  final block = RegExp(r'^(\w+):\n  \(nothing seen\)', multiLine: true);
  final golden = File('test/app/fixtures/feature_off_table.golden').readAsStringSync();
  return {for (final m in block.allMatches(golden)) m.group(1)!};
}

/// The functions [off] says refuse: every one of [Refuses], and those of a stored value that refuse another choice.
List<String>? _refusing(WhenOff off) => switch (off) {
      Refuses(:final functions) || KeepsApplying(:final functions) => functions,
      ShownNoMore() => null,
    };

void main() {
  final functions = _serverFunctions();
  final helpers = {for (final group in _helpers) ...group.names};

  test('every switch of the manifest has its line, and no line is left over', () {
    expect(featureManifest.keys.toSet().difference(whenOffTable.keys.toSet()), isEmpty, reason: 'these have no line');
    expect(whenOffTable.keys.toSet().difference(featureManifest.keys.toSet()), isEmpty, reason: 'these are no switch');
  });

  test('a function that is said to refuse is there and asks for this very switch', () {
    final wrong = [
      for (final MapEntry(key: feature, value: off) in whenOffTable.entries)
        if (_refusing(off) case final refusing?) ...[
          if (refusing.isEmpty && off is Refuses) '${feature.name}: names no function',
          for (final f in refusing)
            if (!functions.containsKey(f))
              '${feature.name}: the server has no function $f'
            else if (!_asksFor(f, feature.dbKey, functions, helpers))
              '${feature.name}: $f never asks for it',
        ],
    ];
    expect(wrong, isEmpty);
  });

  test('every helper is there and is needed', () {
    final idle = [
      for (final h in helpers)
        if (!functions.containsKey(h) || !functions.entries.any((e) => e.key != h && e.value.contains('$h('))) h,
    ];
    expect(idle, isEmpty);
  });

  test('a switch without a visible effect has a gate in the app or on the server', () {
    final sources = {
      for (final f in handWrittenDartFiles('lib')) f.path: f.readAsStringSync(),
    };
    final seen = _nothingSeen();
    expect(seen.length, greaterThan(50), reason: 'the golden file is read');
    final asked = _askedInApp(seen, sources);
    final server = functions.values.join('\n');
    final idle = seen.where(
      (key) => !asked.contains(key) && !RegExp("\\b(?:$_asksBy)\\s*\\([^;]*?'$key'").hasMatch(server),
    );
    expect(idle, isEmpty, reason: 'these switches change nothing');
  });

  test('each text says what goes or what stays', () {
    final wrong = [
      for (final MapEntry(key: feature, value: off) in whenOffTable.entries)
        if (_textFault(feature.name, off.what) case final fault?) '${feature.name}: $fault',
    ];
    expect(wrong, isEmpty);
  });

  test('a switch that keeps applying, or has nothing on a page, has its own sentence, and no other has one', () {
    final l10n = AppLocalizationsEn();
    final written = {
      for (final f in whenOffTable.keys)
        if (ownWhenOffSentence(l10n, f) != null) f,
    };
    final unseen = {
      for (final MapEntry(key: f, value: off) in whenOffTable.entries)
        if (off is ShownNoMore && off.ownSentence) f,
    };
    final keeps = {
      for (final MapEntry(key: f, value: off) in whenOffTable.entries)
        if (off is KeepsApplying) f,
    };
    expect(keeps.union(unseen).difference(written), isEmpty, reason: 'these have no sentence of their own');
    expect(written.difference(keeps.union(unseen)), isEmpty, reason: 'these are described by a general sentence');
    // the general sentence is right for nearly every switch; a sixth exception asks whether it still is
    expect(unseen.length, lessThanOrEqualTo(5));
  });

  group('the rules find what they are for', () {
    const sql = {
      'asks_itself': "if not public.feature_effective(w, 'alpha') then raise",
      'asks_by_helper': 'perform public.alpha_actor(w);',
      'alpha_actor': "if not feature_effective(p_workspace_id, 'alpha') then raise",
      'refuses_itself': "perform public.require_feature(v_member.workspace_id, 'alpha');",
      'asks_nothing': "select 'alpha'",
    };

    test('a function that asks for another switch, or through no named helper, is found', () {
      expect(_asksFor('asks_itself', 'alpha', sql, const {}), isTrue);
      expect(_asksFor('asks_itself', 'beta', sql, const {}), isFalse);
      expect(_asksFor('refuses_itself', 'alpha', sql, const {}), isTrue);
      expect(_asksFor('refuses_itself', 'beta', sql, const {}), isFalse);
      expect(_asksFor('asks_by_helper', 'alpha', sql, const {'alpha_actor'}), isTrue);
      expect(_asksFor('asks_by_helper', 'alpha', sql, const {}), isFalse);
      expect(_asksFor('asks_nothing', 'alpha', sql, const {'alpha_actor'}), isFalse);
    });

    test('a mention in the registry or a constant nobody reads is no gate', () {
      const keys = {'alpha', 'beta', 'gamma'};
      expect(
        _askedInApp(keys, const {
          'lib/features/workspace/domain/levels/x_levels.dart': 'WorkspaceFeature.alpha',
          'lib/features/a.dart': "const String betaKey = 'beta';\nexport 'a.dart' show betaKey;",
        }),
        isEmpty,
      );
      expect(
        _askedInApp(keys, const {
          'lib/features/a.dart': 'on.contains(WorkspaceFeature.alpha)',
          'lib/features/b.dart': "const betaKey = 'beta';\nfinal on = featureOn(keys, betaKey);",
        }),
        {'alpha', 'beta'},
      );
    });

    test('a short text and the name again are refused', () {
      expect(_textFault('photoWall', 'the photos'), isNotNull);
      expect(_textFault('photoWall', 'the photo wall is hidden'), isNotNull);
      expect(_textFault('photoWall', 'the pictures of the members in the hall'), isNull);
    });
  });
}
