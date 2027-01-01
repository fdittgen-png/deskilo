// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A column of a records table that holds figures says so (`kind:`), because
// the table keeps whole only what it is told to: an amount, a count or the
// number of a document without a kind is taken for words, and words are cut
// and broken where the room is short. Counted from zero, in the app and its
// packages.
//
// What a column holds is read off its source: what its `Text` is made of (an
// amount, a count, a rate, a quantity), or what it sorts by (`…Cents`,
// `…Minor`), or that its id or its heading is a document's number.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// A text made by one of these is a figure: `format.money(…)`, `money.formatMinor(…)`, a list's own `_amount(r)`.
final _figure = RegExp(
  r'^_?([\w?]+\.)*(moneyIn\(.*\)\.)?_?(formatMinor|money|number|ratePercent|quantity|amount|amountText|price|fee|total|'
  r'figure|worth)\(',
  dotAll: true,
);

/// A text that is one value and nothing else: a count.
final _count = RegExp(r"""^'(\$\{.*\b(count|length|pct|days|halfDays|qty)\b.*\}|\$(count|n))'$""", dotAll: true);

/// What only figures are sorted by.
final _figureKey = RegExp(r'(Cents|Minor|Minutes|[cC]ount)\b( \?\? .+)?$');

/// The columns in [source] that hold figures and do not say their kind, by id.
List<String> figuresWithoutKind(String source) {
  final found = _Columns();
  parseString(content: source, throwIfDiagnostics: false).unit.accept(found);
  return found.without;
}

class _Columns extends RecursiveAstVisitor<void> {
  final without = <String>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'RecordColumn') _read(node.argumentList);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'RecordColumn') _read(node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  void _read(ArgumentList list) {
    final said = {
      for (final a in list.arguments.whereType<NamedArgument>()) a.name.lexeme: a.argumentExpression,
    };
    if (said.containsKey('kind')) return;
    final texts = _Texts();
    said['cell']?.accept(texts);
    final key = said['sortKey']?.toSource() ?? '';
    final id = said['id']?.toSource() ?? '';
    final named = id == "'number'" || (said['label']?.toSource().endsWith('.invoiceRegisterNumber') ?? false);
    if (named ||
        _figureKey.hasMatch(key) ||
        texts.firsts.any((t) => _figure.hasMatch(t) || _count.hasMatch(t))) {
      without.add(id);
    }
  }
}

/// What each `Text` in a cell shows.
class _Texts extends RecursiveAstVisitor<void> {
  final firsts = <String>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'Text') {
      if (node.argumentList.arguments.firstOrNull case final shown?) firsts.add(shown.argumentExpression.toSource());
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  test('every column of figures says its kind', () {
    final said = {
      for (final f in appAndPackageFiles())
        if (f.readAsStringSync() case final source when source.contains('RecordColumn'))
          if (figuresWithoutKind(source) case final ids when ids.isNotEmpty) f.path: ids,
    };
    expect(
      said,
      isEmpty,
      reason: 'these columns hold figures and do not say so: give each `kind: RecordColumnKind.number` (or '
          'documentNumber), and a rank that says how early it goes',
    );
  });

  group('it finds', () {
    String column(String rest) => "final c = [RecordColumn(id: 'x', label: 'X', $rest)];";

    test('an amount, a count, a rate and a sort by cents', () {
      for (final rest in [
        "cell: (_, r) => Text(format.moneyIn(r.currency).formatMinor(r.totalCents))",
        "cell: (_, r) => Text(_amount(r), overflow: TextOverflow.ellipsis)",
        "cell: (_, r) => Text('\${r.lines.length}')",
        'cell: (_, r) => Text(format.ratePercent(r.pct))',
        'sortKey: (r) => r.priceCents, cell: (_, r) => said(r)',
      ]) {
        expect(figuresWithoutKind(column(rest)), ["'x'"], reason: rest);
      }
      expect(figuresWithoutKind("final c = RecordColumn<Order>(id: 'number', label: 'N', cell: say);"), ["'number'"]);
    });

    test('and lets be a column that says its kind, a name, and a sentence with an amount in it', () {
      for (final rest in [
        'kind: RecordColumnKind.number, cell: (_, r) => Text(format.money(r.cents))',
        'sortKey: (r) => r.name, cell: (_, r) => Text(r.name)',
        'cell: (_, r) => Text(l.plansIncluded(money.formatMinor(r.cents)))',
      ]) {
        expect(figuresWithoutKind(column(rest)), isEmpty, reason: rest);
      }
    });
  });
}
