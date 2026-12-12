// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4404 -- a Demo fake finds a row by id with `DemoTable.indexOfId` / `byId` and replays a request with `Replay`; it does not write the
// search again (`rows.indexWhere((r) => r.id == id)`) in its own file. The count of the hand-written searches in lib/core/demo is
// recorded and only falls: up is a defect, down is written in the ceiling below in the same change. (146 at the first measure.)
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'literal_ratchet.dart';

/// The hand-written id searches of lib/core/demo today. Never raised.
const int _indexWhereCeiling = 144;

/// The code lines of lib/core/demo longer than 120 characters today (comments not counted). Never raised.
const int _longLineCeiling = 185;

void main() {
  test('the Demo fakes search their rows by id with the shared table, and the hand-written searches only fall (#4404)', () {
    final kind = LiteralKind('indexWhere in a Demo fake', RegExp(r'\bindexWhere\('));
    final perFile = countLiterals(filesUnder(['lib/core/demo']), [kind])[kind.name]!;
    expect(
      total(perFile),
      _indexWhereCeiling,
      reason: ratchetMessage(
        rule: 'Demo fakes (#4404): find a row with DemoTable (lib/core/demo/demo_table.dart)',
        kind: kind.name,
        ceiling: _indexWhereCeiling,
        actual: total(perFile),
        perFile: perFile,
      ),
    );
  });

  test('the Demo names a stock place only through demo_stock_ids.dart (#4404)', () {
    // a generated id ('demo-place-new-$n') is a pattern, not a place
    final literal = RegExp(r"'demo-place-(?!new-)[a-z-]+'");
    final offenders = [
      for (final f in filesUnder(['lib/core/demo']))
        if (!f.path.endsWith('demo_stock_ids.dart') && literal.hasMatch(File(f.path).readAsStringSync())) f.path,
    ];
    expect(offenders, isEmpty, reason: 'name the place with DemoStockPlace (lib/core/demo/data/demo_stock_ids.dart)');
  });

  test('the Demo fakes keep their code lines within 120 characters, and the longer ones only fall (#4404)', () {
    final kind = LiteralKind('a code line over 120 characters in a Demo file', RegExp(r'^.{121,}$', multiLine: true));
    final perFile = countLiterals(filesUnder(['lib/core/demo']), [kind])[kind.name]!;
    expect(
      total(perFile),
      _longLineCeiling,
      reason: ratchetMessage(
        rule: 'Demo fakes (#4404): a code line in lib/core/demo stays within 120 characters',
        kind: kind.name,
        ceiling: _longLineCeiling,
        actual: total(perFile),
        perFile: perFile,
      ),
    );
  });
}
