// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5219 (UX-01) -- every nested surface of the app (a task, a sheet, a dialog, a choice menu or a picker opened over
// a page) is reached by a test, excluded with its reason, or held as debt in docs/testing/nested_surfaces/, and the
// debt never grows. A surface is found in the syntax tree of lib (tool/nested_surfaces/scan.dart); it is reached when a
// test names the widget it builds or the public function that opens it -- the floor of the evidence, not a pass. The
// audit's findings are traced to their source in acceptance.json. `dart run tool/nested_surfaces.dart` lowers the
// ledger; it never raises it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/nested_surfaces/ledger.dart';
import '../../tool/nested_surfaces/scan.dart';

List<NestedSurface> _scan(String code, {Set<String> widgets = const {'PlantedForm'}}) =>
    surfacesIn('lib/features/planted/presentation/planted.dart', code, widgets.contains);

void main() {
  group('the scan', () {
    test('a launcher call is a surface keyed by file, launcher and what it builds; its opener is the public function', () {
      final found = _scan('''
Future<void> showPlanted(BuildContext context) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => Padding(padding: EdgeInsets.zero, child: PlantedForm()),
);
class _State {
  void _ask() => showAppDialog<bool>(context: context, builder: (_) => AlertDialog());
  void _day() => showAppDatePicker(context: context);
}
''');
      expect(found.map((s) => s.key), [
        'lib/features/planted/presentation/planted.dart::showTask>PlantedForm',
        'lib/features/planted/presentation/planted.dart::showAppDialog>inline',
        'lib/features/planted/presentation/planted.dart::showAppDatePicker>inline',
      ]);
      expect(found.map((s) => s.opener), ['showPlanted', null, null]);
      expect(found.map((s) => s.where), ['showPlanted', '_State._ask', '_State._day']);
      expect(found.first.module, 'planted');
    });

    test('a form sheet builds what it is given; a static opener of a public class is Class.member', () {
      final found = _scan('''
class PlantedPage {
  static Future<bool> open(BuildContext context) => showAppFormSheet(context, PlantedForm());
}
''');
      expect(found.single.key, endsWith('::showAppFormSheet>PlantedForm'));
      expect(found.single.opener, 'PlantedPage.open');
    });

    test('a launcher defined by the kit calling another is not a surface; a method of a target is not a launcher', () {
      expect(_scan('Future<T?> showTaskSurface<T>(c, b) => showTask<T>(c, size: s, builder: b);'), isEmpty);
      expect(_scan('void f() => navigator.showAppDialog(context: c, builder: b);'), isEmpty);
    });
  });

  group('the ledger', () {
    const path = 'lib/features/planted/presentation/planted.dart';
    NestedSurface surface({String? builds, String? opener, String launcher = 'showAppDialog'}) =>
        NestedSurface(path: path, where: 'f', launcher: launcher, builds: builds, opener: opener);
    const inline = '$path::showAppDialog>inline';

    test('a surface a test names is reached; one it does not is debt, and more of it than the debt fails', () {
      final surfaces = [surface(opener: 'showPlanted'), surface(), surface()];
      expect(unreached(surfaces, {'showPlanted'}), {
        'planted': {inline: 2},
      });
      expect(ledgerProblems(surfaces, {'showPlanted'}, {'planted': ModuleLedger(debt: {inline: 2})}), isEmpty);
      expect(
        ledgerProblems(surfaces, {'showPlanted'}, {'planted': ModuleLedger(debt: {inline: 1})}).single,
        contains('2 surface(s) no test reaches, the ledger holds 1'),
      );
      expect(ledgerProblems(surfaces, {'showPlanted'}, {}).single, contains('the ledger holds 0'));
    });

    test('a debt above what is left is slack, not a failure; the lowering writes what is left', () {
      final surfaces = [surface()];
      final ledger = {'planted': ModuleLedger(debt: {inline: 3})};
      expect(ledgerProblems(surfaces, {}, ledger), isEmpty);
      expect(ledgerSlack(surfaces, {}, ledger), ['$inline: 3 -> 1']);
      final lowered = lowerLedger(surfaces, {}, ledger);
      expect(lowered.refused, isEmpty);
      expect(lowered.ledger['planted']!.debt, {inline: 1});
    });

    test('a moved surface takes the debt its module freed for its kind; a new one is refused', () {
      const moved = NestedSurface(path: '$path.split.dart', where: 'f', launcher: 'showAppDialog');
      final ledger = {'planted': ModuleLedger(debt: {inline: 1})};
      final carried = lowerLedger([moved], {}, ledger);
      expect(carried.refused, isEmpty);
      expect(carried.ledger['planted']!.debt, {moved.key: 1});

      final grown = lowerLedger([moved, surface()], {}, ledger);
      expect(grown.refused, hasLength(1));
      final otherKind = lowerLedger([surface(launcher: 'showTask')], {}, ledger);
      expect(otherKind.refused.single, contains('showTask>inline'));
    });

    test('an exclusion covers its surfaces, needs a reason and must name a surface', () {
      final surfaces = [surface()];
      expect(ledgerProblems(surfaces, {}, {'planted': ModuleLedger(excluded: {inline: 'a plain yes/no'})}), isEmpty);
      expect(
        ledgerProblems(surfaces, {}, {'planted': ModuleLedger(excluded: {inline: ' '})}).single,
        contains('without a reason'),
      );
      expect(
        ledgerProblems([], {}, {'planted': ModuleLedger(excluded: {inline: 'gone'})}).single,
        contains('no such surface'),
      );
    });
  });

  group('the repository', () {
    final root = Directory.current.path;
    final surfaces = scanNestedSurfaces(root);

    test('the scan finds the surfaces of lib', () {
      expect(surfaces, isNotEmpty);
      expect(surfaces.map((s) => s.launcher).toSet(), containsAll(['showTask', 'showAppDialog']));
    });

    test('every surface is reached by a test, excluded with its reason, or held as debt that never grows', () {
      final problems = ledgerProblems(surfaces, testCorpus(root), readLedger(root));
      expect(problems, isEmpty, reason: '${problems.join('\n')}\n\nThen run `$ledgerCommand`.');
    });

    test('each traced finding names known rules, a source that exists and the proof that closes it', () {
      final rows = readAcceptance(root);
      expect(rows.map((r) => r.issue), containsAll([5234, 5235, 5236, 5237]));
      final problems = acceptanceProblems(root, rows);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });
}
