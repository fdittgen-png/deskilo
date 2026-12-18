// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §2) -- transitions that must keep what the owner meant: one table, a row per start, action and what must
// hold, in three classes. A defect row fails on the commit before its leaf and passes after; an invariant row was
// green before and stays green (no failing baseline is manufactured); a new row meets its leaf's contract. A row whose
// proof needs the database or a screen points at the test of its own leaf, which this table checks is still there,
// instead of a second implementation of that leaf here. The two recipe rows of #3705 are withdrawn with it.
import 'dart:io';

import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_readiness.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Class { defect, invariant, isNew, withdrawn }

/// A row: what it starts from, what is done, what must hold, its leaf, and how it is proved.
typedef _Row = ({
  _Class kind,
  String start,
  String action,
  String mustHold,
  String leaf,
  void Function()? check,
  ({String file, String test})? evidence,
});

SetupAnswers _only(String question) =>
    const SetupAnswers().withAnswer(question, yes: true);

final List<_Row> _table = [
  (
    kind: _Class.defect,
    start: 'Studio, places off',
    action: 'answers "public page: yes"',
    mustHold: 'places stay off',
    leaf: '#3702',
    check: () {
      final r = recommendSetupLevels(_only('public_page'), booksPlaces: false);
      expect(r[SetupProcess.bookings]!.level, 'none');
      expect(r[SetupProcess.presentation]!.level, 'public');
    },
    evidence: null,
  ),
  (
    kind: _Class.defect,
    start: 'Money invoices, tax held at vat',
    action: 'an answer that would lower money',
    mustHold: 'money held, reason shown',
    leaf: '#3702',
    check: () {
      final recommended = recommendSetupLevels(const SetupAnswers());
      final candidate = {
        for (final p in SetupProcess.values) p: recommended[p]!.level,
        SetupProcess.tax: 'vat',
      };
      final checked = holdRecomputedAtNeeds(candidate, {SetupProcess.money});
      expect(checked.vector[SetupProcess.money], 'invoices');
      expect(
        checked.held[SetupProcess.money]!.by,
        SetupProcess.tax,
        reason: 'the reason: tax needs it',
      );
    },
    evidence: null,
  ),
  (
    kind: _Class.defect,
    start: 'One site',
    action: 'asks for a door tablet',
    mustHold: 'no resource features proposed',
    leaf: '#3704',
    check: () {
      final r = recommendSetupLevels(_only('door_tablet'));
      expect(
        r[SetupProcess.bookings]!.level,
        'simple',
        reason: 'the tablet needs simple bookings, not resources',
      );
    },
    evidence: (
      file: 'test/features/workspace/setup_additions_test.dart',
      test: 'a tablet at the door asks bookings simple and the door tablet, no rooms, parking or sites',
    ),
  ),
  (
    kind: _Class.defect,
    start: 'VAT features on, confirmed regime not registered',
    action: 'opens the questionnaire',
    mustHold: '"registered: no"',
    leaf: '#3703',
    check: null,
    evidence: (
      file: 'test/features/workspace/setup_answer_sources_test.dart',
      test: 'a confirmed VAT regime answers from the record; an unconfirmed one stays asked',
    ),
  ),
  (
    kind: _Class.defect,
    start: 'Kind saved while flags move',
    action: 'Apply',
    mustHold: 'nothing written',
    leaf: '#3713',
    check: null,
    evidence: (
      file: 'supabase/tests/database/486_business_kind_stage_events.sql',
      test: 'features planned on a read-set that moved refuse the whole confirmation',
    ),
  ),
  (
    kind: _Class.invariant,
    start: 'Parent off, child stored on',
    action: 'parent on again',
    mustHold: 'child effective again',
    leaf: '—',
    check: () {
      const child = WorkspaceFeature.invoicing;
      final parent = featureManifest[child]!.requires!;
      expect(
        effectiveFeatures({child}),
        isNot(contains(child)),
        reason: 'the child waits while its parent is off',
      );
      expect(
        effectiveFeatures({child, ...requirementChain(child)}),
        contains(child),
      );
      expect(requirementChain(child), contains(parent));
    },
    evidence: null,
  ),
  (
    kind: _Class.invariant,
    start: 'Any, one level set by hand',
    action: 'one unrelated answer',
    mustHold: 'the level survives',
    leaf: '#3702',
    check: () {
      // only the processes whose rules name the answer are recomputed: a bookings level set by hand stays
      expect(
        setupProcessesNaming(['public_page']),
        isNot(contains(SetupProcess.bookings)),
      );
      expect(setupProcessesNaming(['public_page']), {
        SetupProcess.presentation,
      });
    },
    evidence: null,
  ),
  (
    kind: _Class.withdrawn,
    start: 'Two recipes sharing invoicing',
    action: 'removes one',
    mustHold: 'invoicing stays, with its reason',
    leaf: '#3705 (closed as not planned, 12 Dec 2026: a business of several kinds is its primary kind plus switches)',
    check: null,
    evidence: null,
  ),
  (
    kind: _Class.withdrawn,
    start: 'Customised parameter',
    action: 'a recipe default changes',
    mustHold: 'value unchanged unless reviewed',
    leaf: '#3705 (closed as not planned, 12 Dec 2026: there are no recipe defaults to change)',
    check: null,
    evidence: null,
  ),
  (
    kind: _Class.isNew,
    start: 'Configuration stored before this epic',
    action: 'load, apply untouched',
    mustHold: 'nothing changes',
    leaf: '#3703, #3704',
    check: null,
    evidence: (
      file: 'test/features/workspace/setup_additions_test.dart',
      test: 'for every level vector, the levels and their earlier additions switch on what the levels did before',
    ),
  ),
  (
    kind: _Class.isNew,
    start: 'Provider does not answer',
    action: 'readiness check',
    mustHold: 'uncertain, never "done"',
    leaf: '#3706',
    check: () {
      final sections = ReadinessSection.listFromJson([
        {'section': 'payments', 'required': true, 'route': '/x'},
        {
          'section': 'payments',
          'state': 'unavailable',
          'required': true,
          'route': '/x',
        },
      ]);
      expect(
        [for (final s in sections) s.state],
        [ReadinessState.unverified, ReadinessState.unavailable],
      );
      expect(sections.where((s) => s.state == ReadinessState.ready), isEmpty);
      expect(
        sections.where((s) => s.blocking),
        isEmpty,
        reason: 'shown, never demanded: offline is not missing setup',
      );
    },
    evidence: null,
  ),
  (
    kind: _Class.isNew,
    start: 'Optional area undecided',
    action: 'continues setup',
    mustHold: 'not blocked',
    leaf: '#3703',
    check: null,
    evidence: (
      file: 'test/features/workspace/setup_answer_sources_test.dart',
      test: 'sources, undecided answers and the catalogue round-trip; a record is never stored',
    ),
  ),
];

void main() {
  test('the table has every row of #3707, each in its class', () {
    expect(_table, hasLength(12));
    expect(
      [for (final r in _table) r.kind],
      [
        ..._repeat(_Class.defect, 5),
        ..._repeat(_Class.invariant, 2),
        ..._repeat(_Class.withdrawn, 2),
        ..._repeat(_Class.isNew, 3),
      ],
    );
    for (final r in _table) {
      expect(
        r.kind == _Class.withdrawn || r.check != null || r.evidence != null,
        isTrue,
        reason: '${r.start}: a live row is proved here or by its leaf',
      );
    }
  });

  for (final r in _table) {
    final name =
        '${r.kind.name} (${r.leaf}): ${r.start} -- ${r.action} -- ${r.mustHold}';
    if (r.check case final check?) test(name, check);
    if (r.evidence case (file: final file, test: final proving)?) {
      test('$name: proved by its leaf in $file', () {
        final source = File(file);
        expect(source.existsSync(), isTrue, reason: '$file is gone');
        expect(
          source.readAsStringSync(),
          contains(proving),
          reason: 'the proving test "$proving" is gone from $file',
        );
      });
    }
  }
}

List<_Class> _repeat(_Class c, int n) => List.filled(n, c);
