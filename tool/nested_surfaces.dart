// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5219 -- lowers the ledger of the nested surfaces no test reaches (docs/testing/nested_surfaces/) to what is left,
// and carries a moved surface's debt along within its module. It never raises one: a new surface no test reaches is
// refused (exit 1, nothing written) -- name it in a test, or exclude it with its reason.
//
//   dart run tool/nested_surfaces.dart          lower the ledger
//   dart run tool/nested_surfaces.dart --check  only say what is wrong
import 'dart:io';

import 'nested_surfaces/ledger.dart';
import 'nested_surfaces/scan.dart';

void main(List<String> args) {
  final root = Directory.current.path;
  final surfaces = scanNestedSurfaces(root);
  final corpus = testCorpus(root);
  final ledger = readLedger(root);
  if (args.contains('--check')) {
    final problems = ledgerProblems(surfaces, corpus, ledger)..forEach(stdout.writeln);
    for (final s in ledgerSlack(surfaces, corpus, ledger)) {
      stdout.writeln('to lower: $s');
    }
    exitCode = problems.isEmpty ? 0 : 1;
    return;
  }
  final lowered = lowerLedger(surfaces, corpus, ledger);
  if (lowered.refused.isNotEmpty) {
    lowered.refused.forEach(stderr.writeln);
    stderr.writeln('nothing written: name each surface in a test, or exclude it with its reason');
    exitCode = 1;
    return;
  }
  writeLedger(root, lowered.ledger);
  final left = lowered.ledger.values.expand((l) => l.debt.values).fold(0, (a, b) => a + b);
  stdout.writeln('ledger written: $left surface(s) no test reaches yet');
}
