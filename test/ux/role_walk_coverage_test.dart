// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which rows of the surface manifest a role walk opens. The record is test/fixtures/surface_walks.json: a row is walked,
// with the walks that open it and the windows they run in, or blocked, with the reason. A row of the manifest that the
// record does not name is not walked: listing those too would make every new surface change two files. There is no total,
// for the same reason. The record is written from the tables of the walks, never by hand:
//
//   UPDATE_SURFACE_WALKS=1 flutter test test/ux/role_walk_coverage_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'role_walk_finance.dart' show financeWalks;
import 'role_walk_kit.dart';
import 'role_walk_me.dart' show meWalks;
import 'role_walk_member.dart' show memberWalks;
import 'role_walk_owner.dart' show ownerWalks;
import 'role_walk_practitioner.dart' show practitionerWalks;
import 'role_walk_public.dart' show publicWalks;
import 'role_walk_rows.dart';
import 'role_walk_till.dart' show tillWalks;

const _record = 'test/fixtures/surface_walks.json';

/// The walks of each role.
final _walks = <String, List<SurfaceWalk>>{
  'public': publicWalks,
  'me': meWalks,
  'member': memberWalks,
  'owner': ownerWalks,
  'practitioner': practitionerWalks,
  'finance': financeWalks,
  'till': tillWalks,
};

/// The surfaces a walk was tried on and cannot pass, with the reason.
const _blocked = <String, String>{
  'lib/features/money/presentation/screens/suppliers_desk.dart::SuppliersDesk._table::RecordsTable>-':
      'opening a supplier beside the table, at 1366x768 and 1920x1080, overflows: the amounts owed do not scroll',
  'lib/features/money/presentation/counter_receipt_view.dart::showCounterReceiptSheet::showAppSheet>_CounterReceiptSheet':
      'opened from the receipts of the till, the Demo shows "no longer an open draft" instead of the issued receipt',
  'lib/core/files/file_saver_io.dart::_pickWithFileSelector::getSaveLocation>-':
      "the save window belongs to the operating system: a widget test cannot open or read it",
};

/// The record as the tables say it: one line per row, in the order of the keys.
String _encode() {
  final lines = <String, Map<String, Object?>>{
    for (final MapEntry(:key, value: reason) in _blocked.entries) key: {'status': 'blocked', 'reason': reason},
  };
  for (final MapEntry(key: role, value: walks) in _walks.entries) {
    for (final w in walks) {
      final line = lines[w.row] ??= {'status': 'walked', 'walks': <Object?>[]};
      (line['walks'] as List<Object?>?)?.add({
        'role': role,
        'walk': w.name,
        if (w.sizes != walkSizes) 'sizes': w.sizes.map(sizeName).toList(),
        'sizesReason': ?w.sizesReason,
        'missing': ?w.missing,
      });
    }
  }
  final keys = lines.keys.toList()..sort();
  return '{\n  "surfaces": {\n'
      '${[for (final k in keys) '    ${jsonEncode(k)}: ${jsonEncode(lines[k])}'].join(',\n')}\n'
      '  }\n}\n';
}

void main() {
  test('the record of the walked surfaces says what the walks open', () {
    final file = File(_record);
    if (Platform.environment['UPDATE_SURFACE_WALKS'] == '1') file.writeAsStringSync(_encode());
    expect(file.readAsStringSync(), _encode(), reason: 'write it again, as the head of this file says');
  });

  test('every walked or blocked surface is a row of the manifest that a page opens', () {
    final named = {..._blocked.keys, for (final walks in _walks.values) for (final w in walks) w.row};
    final unknown = [
      for (final k in named)
        if (manifestRows[k] == null || manifestRows[k]!.containsKey('excluded')) k,
    ];
    expect(unknown, isEmpty, reason: unknown.join('\n'));
  });

  test('a blocked surface has its reason and is not walked as well', () {
    for (final MapEntry(:key, :value) in _blocked.entries) {
      expect(value.trim(), isNotEmpty, reason: key);
      expect([for (final walks in _walks.values) for (final w in walks) if (w.row == key) w.name], isEmpty, reason: key);
    }
  });

  test('every role walks, and a walk at fewer sizes says why', () {
    for (final MapEntry(key: role, value: walks) in _walks.entries) {
      expect(walks, isNotEmpty, reason: role);
      for (final w in walks) {
        expect(w.sizes == walkSizes, w.sizesReason == null, reason: '$role: ${w.name}');
      }
    }
  });
}
