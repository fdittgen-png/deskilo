// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A form opens as a task (`showTask`, `showAppFormSheet`): a sheet on a phone, a dialog on a tablet, a side panel at the
// desk, with the question before typed work is lost. An `AlertDialog` that holds two input fields or more is a form in the
// wrong frame, and is refused. The dialogs that were there when this was written are the list below, which only shrinks.
//
// The count is read from the syntax tree of the file the dialog is in. It follows what the dialog uses there (a helper
// method, a getter, a local list, a widget of the same file), and a part that names itself Fields counts as two.
//
// Known limits: fields inside a widget of another file are seen only by that widget's name, and of two branches the one
// with more fields counts.
import 'dart:math' as math;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The dialogs with two input fields or more, by file. Remove a line when its form opens as a task; never add one.
const _today = <String, int>{
  'lib/features/me/presentation/about_dialog.dart': 1,
  'lib/features/money/presentation/vat_filing_facts_dialogs.dart': 1,
  'lib/features/money/presentation/widgets/asset_valuation_manual.dart': 1,
  'lib/features/money/presentation/widgets/bank_line_close_dialogs.dart': 1,
  'lib/features/money/presentation/widgets/dunning_rules_dialog.dart': 1,
  'lib/features/money/presentation/widgets/lease_match_dialog.dart': 1,
  'lib/features/money/presentation/widgets/move_credit_dialog.dart': 1,
  'lib/features/money/presentation/widgets/purchase_exchange_rate.dart': 1,
  'lib/features/money/presentation/widgets/purchase_offset_dialog.dart': 1,
  'lib/features/money/presentation/widgets/purchase_payment_dialogs.dart': 1,
  'lib/features/money/presentation/widgets/saft_standard_accounts_dialog.dart': 1,
  'lib/features/money/presentation/widgets/supplier_lookup_dialog.dart': 1,
  'lib/features/profile/presentation/widgets/account_settings_dialogs.dart': 1,
  'lib/features/sessions/presentation/practitioner_engagement_dialog.dart': 1,
  'lib/features/stock/presentation/item_group_assign_dialog.dart': 1,
  'lib/features/workspace/presentation/member_einvoice_address_tile.dart': 1,
};

/// A widget a value is entered in: a field by its name, or a choice from a list.
final _oneField = RegExp(r'^_?[A-Z]\w*Field$|^_?(App\w*)?Dropdown\w*$|^DropdownMenu$');

/// A part made of several fields.
final _manyFields = RegExp(r'^_?[A-Z]\w*Fields$');

/// A call that opens another surface: its fields are not the dialog's.
final _opener = RegExp(r'^show[A-Z]');

/// The argument of a control that says what it does when used.
final _callback = RegExp(r'^on[A-Z]');

/// Counts the input fields of one dialog, following the declarations of its own file.
class _FieldCount {
  _FieldCount(this._unit);

  final CompilationUnit _unit;

  /// The declarations being followed, so one that uses itself ends.
  final _open = <AstNode>{};

  /// The fields [node] shows.
  int of(AstNode? node) => switch (node) {
    null => 0,
    IfElement(:final thenElement, :final elseElement) => math.max(of(thenElement), of(elseElement)),
    IfStatement(:final thenStatement, :final elseStatement) => math.max(of(thenStatement), of(elseStatement)),
    ConditionalExpression(:final thenExpression, :final elseExpression) => math.max(of(thenExpression), of(elseExpression)),
    SwitchExpression(:final cases) => cases.map((c) => of(c.expression)).fold(0, math.max),
    // a field drawn for each item of a list is several
    ForElement(:final body) => 2 * of(body),
    NamedArgument(:final name) when _callback.hasMatch(name.lexeme) => 0,
    InstanceCreationExpression(:final constructorName, :final argumentList) => _made(
      constructorName.type.name.lexeme,
      node,
      argumentList,
    ),
    MethodInvocation(:final target, :final methodName, :final argumentList) =>
      _opener.hasMatch(methodName.name)
          ? 0
          : target == null || target is ThisExpression
          ? _made(methodName.name, node, argumentList)
          : of(target) + of(argumentList),
    PrefixedIdentifier(:final prefix) => of(prefix),
    PropertyAccess(:final target, :final propertyName) => target is ThisExpression ? of(propertyName) : of(target),
    SimpleIdentifier(:final name) => _follow(name, node),
    _ => _inside(node),
  };

  /// The fields of everything directly in [node].
  int _inside(AstNode node) => node.childEntities.whereType<AstNode>().map(of).fold(0, (a, b) => a + b);

  /// The fields of what [name] makes at [from], given [arguments]: a widget, or what a helper of this file returns.
  int _made(String name, AstNode from, ArgumentList arguments) {
    if (_manyFields.hasMatch(name)) return 2;
    if (_oneField.hasMatch(name)) return 1;
    return _follow(name, from) + of(arguments);
  }

  /// The fields of the declaration [name] stands for at [from]; none when it is not of this file.
  int _follow(String name, AstNode from) {
    final declared = _declaration(name, from);
    if (declared == null || !_open.add(declared)) return 0;
    final count = switch (declared) {
      ClassDeclaration() => _ofClass(declared),
      VariableDeclaration(:final initializer) => of(initializer),
      MethodDeclaration(:final body) => of(body),
      FunctionDeclaration(:final functionExpression) => of(functionExpression.body),
      _ => 0,
    };
    _open.remove(declared);
    return count;
  }

  /// The fields a widget class of this file builds, itself or through its state.
  int _ofClass(ClassDeclaration widget) {
    final build = _member(widget, 'build');
    if (build != null) return _follow('build', build);
    final state = _member(widget, 'createState');
    return state is MethodDeclaration ? of(state.body) : 0;
  }

  /// What [name] means at [from]: a local variable, a member of the class around it, or a declaration of the file.
  AstNode? _declaration(String name, AstNode from) {
    for (AstNode? at = from; at != null; at = at.parent) {
      if (at is Block) {
        for (final statement in at.statements.whereType<VariableDeclarationStatement>()) {
          for (final v in statement.variables.variables) {
            if (v.name.lexeme == name) return v;
          }
        }
      }
      if (at is ClassDeclaration) {
        final member = _member(at, name);
        if (member != null) return member;
      }
    }
    for (final d in _unit.declarations) {
      if (d is ClassDeclaration && d.namePart.typeName.lexeme == name) return d;
      if (d is FunctionDeclaration && d.name.lexeme == name) return d;
      if (d is TopLevelVariableDeclaration) {
        for (final v in d.variables.variables) {
          if (v.name.lexeme == name) return v;
        }
      }
    }
    return null;
  }

  /// The method, getter or field [name] of [owner].
  static AstNode? _member(ClassDeclaration owner, String name) {
    for (final m in owner.body.members) {
      if (m is MethodDeclaration && m.name.lexeme == name) return m;
      if (m is FieldDeclaration) {
        for (final v in m.fields.variables) {
          if (v.name.lexeme == name) return v;
        }
      }
    }
    return null;
  }
}

/// The arguments of every `AlertDialog` made in [node].
Iterable<ArgumentList> _dialogs(AstNode node) sync* {
  for (final child in node.childEntities.whereType<AstNode>()) {
    if (child case InstanceCreationExpression(:final constructorName, :final argumentList)
        when constructorName.type.name.lexeme == 'AlertDialog') {
      yield argumentList;
    } else if (child case MethodInvocation(:final target, :final methodName, :final argumentList)
        when methodName.name == 'AlertDialog' || target is SimpleIdentifier && target.name == 'AlertDialog') {
      yield argumentList;
    }
    yield* _dialogs(child);
  }
}

/// How many dialogs of [source] hold two input fields or more.
int formDialogs(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  return _dialogs(unit).where((dialog) => _FieldCount(unit).of(dialog) >= 2).length;
}

void main() {
  test('a dialog with two fields is a form, wherever the file keeps the second one; one with a single field is not', () {
    const two = {
      'in the dialog': "f() => AlertDialog(content: Column(children: [AppTextField(label: 'a'), TextField()]));",
      'one of them a list': 'f() => AlertDialog(content: Column(children: [TextField(), DropdownButtonFormField<int>(items: [])]));',
      'by a helper': 'class A { Widget _own(int i) => AppTextField(); '
          'Widget build(c) => AlertDialog(content: Column(children: [_own(1), _own(2)])); }',
      'in a local list': 'f() { final fields = [TextField(), TextField()]; return AlertDialog(content: Column(children: fields)); }',
      'in a widget of the file': 'f() => const AlertDialog(content: _Body()); '
          'class _Body extends StatefulWidget { State<_Body> createState() => _BodyState(); } '
          'class _BodyState extends State<_Body> { Widget build(c) => Column(children: [TextField(), TextField()]); }',
      'by a shared part': 'class A { late final _party = PartyFields(); '
          'Widget build(c) => AlertDialog(content: Column(children: [..._party.widgets()])); }',
      'for each item': 'f(all) => AlertDialog(content: Column(children: [for (final a in all) TextField()]));',
      'adaptive': 'f() => AlertDialog.adaptive(content: Column(children: [TextField(), TextField()]));',
    };
    two.forEach((where, source) => expect(formDialogs(source), 1, reason: where));
    const fewer = {
      'one field': 'f() => AlertDialog(content: TextField());',
      'one of two': 'f(x) => AlertDialog(content: x ? TextField() : AppTextField());',
      'behind a button': 'f() => AlertDialog(content: TextField(), actions: [TextButton(onPressed: () => g())]); '
          'g() => Column(children: [TextField(), TextField()]);',
      'no dialog': 'f() => Column(children: [TextField(), TextField()]);',
    };
    fewer.forEach((where, source) => expect(formDialogs(source), 0, reason: where));
  });

  test('no form is a dialog of its own, except those of the list, which only shrinks', () {
    final found = {
      for (final f in handWrittenDartFiles('lib'))
        if (f.readAsStringSync() case final source when source.contains('AlertDialog'))
          if (formDialogs(source) case final n when n > 0) f.path.replaceAll(r'\', '/'): n,
    };
    final more = [for (final MapEntry(:key, value: n) in found.entries) if (n > (_today[key] ?? 0)) '$key: $n, listed ${_today[key] ?? 0}'];
    expect(more, isEmpty, reason: 'open the form with showTask or showAppFormSheet:\n${more.join('\n')}');
    final fewer = [for (final MapEntry(:key, value: n) in _today.entries) if (n > (found[key] ?? 0)) '$key: ${found[key] ?? 0}, listed $n'];
    expect(fewer, isEmpty, reason: 'lower the list to what is left:\n${fewer.join('\n')}');
  });
}
