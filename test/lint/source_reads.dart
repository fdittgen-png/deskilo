// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reads of the server a Dart file holds, with every text they can be sent
// with, found by the syntax alone: constants, parameters of the file's own
// functions and closures are followed to what they stand for. What the syntax
// does not show is told apart from what is empty.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// One read of the source: every table and every select string it can be sent
/// with. Null stands for "the syntax does not show it".
typedef SourceRead = ({String place, Set<String>? tables, Set<String>? selects, String written});

/// The reads of a set of Dart files, found by their syntax alone.
class SourceReads {
  /// [sources] maps a path to the text of the file. [known] gives the text of a
  /// constant that the program works out itself ("path:name"), so that whoever
  /// asks can take it from the program instead of from the syntax.
  SourceReads(this.sources, {this.known = const {}});

  final Map<String, String> sources;
  final Map<String, String> known;
  final _units = <String, CompilationUnit>{};

  /// The parsed file at [path], kept: a constant is often asked for again.
  CompilationUnit _unit(String path) =>
      _units[path] ??= parseString(content: sources[path]!, throwIfDiagnostics: false).unit;

  static final _select = RegExp(r'\.select\b');
  static final _narrowing = RegExp(r'\.select\(\s*\(\s*\w+\s*\)\s*(?:=>|\{)');

  /// Every `.select(...)` with an argument that can go to the server. The
  /// `select` of a provider takes a function and is no read; one that takes a
  /// value is left out only where the file names no server client.
  List<SourceRead> all() {
    for (final entry in known.keys) {
      final at = entry.lastIndexOf(':');
      final path = entry.substring(0, at);
      if (!sources.containsKey(path) || !_constantsIn(path).containsKey(entry.substring(at + 1))) {
        throw ArgumentError.value(entry, 'known', 'there is no such constant any more');
      }
    }
    final reads = <SourceRead>[];
    for (final MapEntry(key: path, value: text) in sources.entries) {
      // Most of the app's selects narrow a provider with a function. A file with
      // no other kind is not parsed.
      if (_select.allMatches(text).length == _narrowing.allMatches(text).length) continue;
      final unit = _unit(path);
      final server = _speaksToServer(path);
      for (final call in _callsOf('select', unit)) {
        final argument = call.argumentList.arguments.firstOrNull?.argumentExpression;
        if (argument == null || argument is FunctionExpression) continue;
        final from = _tableOf(call.target);
        final selects = _values(argument, path);
        final joined = selects?.any((s) => s.contains('(')) ?? false;
        if (from == null && !joined && (selects != null || !server)) continue;
        reads.add((
          place: '$path:${unit.lineInfo.getLocation(call.methodName.offset).lineNumber}',
          tables: from == null ? null : _values(from, path),
          selects: selects,
          written: argument.toSource(),
        ));
      }
    }
    return reads;
  }

  /// Whether the file at [path], or the library it is a part of, may hold a
  /// query of the server.
  bool _speaksToServer(String path) {
    final text = sources[path]!;
    return text.contains('SupabaseClient') || text.contains('package:supabase') || text.contains('package:postgrest') || text.contains(RegExp(r'^part of ', multiLine: true));
  }

  /// The argument of the `from` the chain [target] starts with, or null.
  Expression? _tableOf(Expression? target) {
    var at = target;
    while (at != null) {
      switch (at) {
        case MethodInvocation(:final methodName, :final argumentList) when methodName.name == 'from':
          return argumentList.arguments.firstOrNull?.argumentExpression;
        case MethodInvocation(target: final before):
          at = before;
        case PropertyAccess(target: final before):
          at = before;
        case ParenthesizedExpression(:final expression):
          at = expression;
        case AwaitExpression(:final expression):
          at = expression;
        case SimpleIdentifier():
          at = _localBefore(at)?.initializer;
        default:
          return null;
      }
    }
    return null;
  }

  /// Every text [e] can hold in the file at [path], or null when the syntax does
  /// not show them all. [asked] holds the names being followed, so a name that
  /// leads back to itself ends.
  Set<String>? _values(Expression e, String path, [Set<Object> asked = const {}]) {
    switch (e) {
      case SimpleStringLiteral(:final value):
        return {value};
      case AdjacentStrings(:final strings):
        return _joined([for (final s in strings) _values(s, path, asked)]);
      case StringInterpolation(:final elements):
        return _joined([
          for (final part in elements)
            switch (part) {
              InterpolationString(:final value) => {value},
              InterpolationExpression(:final expression) => _values(expression, path, asked),
            },
        ]);
      case ParenthesizedExpression(:final expression):
        return _values(expression, path, asked);
      case ConditionalExpression(:final thenExpression, :final elseExpression):
        return _either([_values(thenExpression, path, asked), _values(elseExpression, path, asked)]);
      case BinaryExpression(:final leftOperand, :final operator, :final rightOperand) when operator.lexeme == '+':
        return _joined([_values(leftOperand, path, asked), _values(rightOperand, path, asked)]);
      case SimpleIdentifier():
        return _ofName(e, path, asked);
      case PrefixedIdentifier(:final prefix, :final identifier):
        return _ofConstant('${prefix.name}.${identifier.name}', path, asked);
      default:
        return null;
    }
  }

  /// The texts of the parts put behind each other, in every combination.
  static Set<String>? _joined(List<Set<String>?> parts) {
    var texts = {''};
    for (final part in parts) {
      if (part == null) return null;
      texts = {for (final t in texts) for (final p in part) '$t$p'};
    }
    return texts;
  }

  /// The texts of all [ways], null when one of them is not shown.
  static Set<String>? _either(Iterable<Set<String>?> ways) {
    final texts = <String>{};
    for (final way in ways) {
      if (way == null) return null;
      texts.addAll(way);
    }
    return texts;
  }

  /// The texts behind a bare name: a variable above it, a parameter of a
  /// function around it, else a constant.
  Set<String>? _ofName(SimpleIdentifier name, String path, Set<Object> asked) {
    final local = _localBefore(name);
    final parameter = _parameter(name);
    // The nearer of the two is the one meant.
    if (local != null && (parameter == null || local.offset > parameter.$1.offset)) {
      final initializer = local.initializer;
      if (initializer == null || !(local.isFinal || local.isConst) || asked.contains(local)) return null;
      return _values(initializer, path, {...asked, local});
    }
    if (parameter != null) return _ofParameter(parameter.$1, parameter.$2, path, asked);
    return _ofConstant(name.name, path, asked);
  }

  /// The local variable [name] means, or null.
  static VariableDeclaration? _localBefore(SimpleIdentifier name) {
    for (AstNode? at = name.parent; at != null; at = at.parent) {
      if (at is! Block) continue;
      for (final statement in at.statements.reversed) {
        // A name inside its own declaration means something further out.
        if (statement.end > name.offset || statement is! VariableDeclarationStatement) continue;
        for (final v in statement.variables.variables) {
          if (v.name.lexeme == name.name) return v;
        }
      }
    }
    return null;
  }

  /// The parameter [name] means and the function that takes it, or null.
  static (FormalParameter, AstNode)? _parameter(SimpleIdentifier name) {
    for (AstNode? at = name.parent; at != null; at = at.parent) {
      final list = switch (at) {
        FunctionExpression(:final parameters) => parameters,
        MethodDeclaration(:final parameters) => parameters,
        _ => null,
      };
      for (final p in list?.parameters ?? const <FormalParameter>[]) {
        if (p.name?.lexeme == name.name) return (p, at);
      }
    }
    return null;
  }

  /// The texts [parameter] is given at every call of [function] in the file. A
  /// function other files can call, or one handed on as a value, does not show
  /// all its calls: null.
  Set<String>? _ofParameter(FormalParameter parameter, AstNode function, String path, Set<Object> asked) {
    if (asked.contains(parameter)) return null;
    final seen = {...asked, parameter};
    final list = parameter.parent;
    if (list is! FormalParameterList) return null;
    final index = list.parameters.indexOf(parameter);
    final parent = function.parent;
    final List<ArgumentList>? calls;
    if (function is FunctionExpression && parent is! FunctionDeclaration) {
      calls = _callsOfClosure(function);
    } else {
      final name = function is MethodDeclaration ? function.name.lexeme : (parent! as FunctionDeclaration).name.lexeme;
      final local = parent is FunctionDeclaration && parent.parent is FunctionDeclarationStatement;
      calls = name.startsWith('_') || local ? _callsOfName(name, function.root) : null;
    }
    if (calls == null || calls.isEmpty) return null;
    return _either([
      for (final arguments in calls)
        switch (_argument(arguments, parameter, index)) {
          final given? => _values(given, path, seen),
          null => null,
        },
    ]);
  }

  /// What [arguments] gives for [parameter], the [index]th of its function.
  static Expression? _argument(ArgumentList arguments, FormalParameter parameter, int index) {
    if (parameter.isNamed) {
      return arguments.arguments
          .whereType<NamedArgument>()
          .where((a) => a.name.lexeme == parameter.name?.lexeme)
          .firstOrNull
          ?.argumentExpression;
    }
    final positional = [for (final a in arguments.arguments) if (a is! NamedArgument) a.argumentExpression];
    return index < positional.length ? positional[index] : null;
  }

  /// The calls of a closure that is handed to a function of the same file: the
  /// places where that function calls the parameter it took it as.
  static List<ArgumentList>? _callsOfClosure(FunctionExpression closure) {
    final arguments = closure.parent;
    final call = arguments?.parent;
    if (arguments is! ArgumentList || call is! MethodInvocation) return null;
    final index = [for (final a in arguments.arguments) if (a is! NamedArgument) a].indexWhere((a) => identical(a, closure));
    final takers = _Functions.named(call.methodName.name, closure.root);
    if (index < 0 || takers.length != 1) return null;
    final (parameters, body) = takers.single;
    final taken = parameters?.parameters.elementAtOrNull(index)?.name?.lexeme;
    return taken == null ? null : _callsOfName(taken, body);
  }

  /// The arguments of every call of [name] inside [scope], or null when [name]
  /// is also used as a value there.
  static List<ArgumentList>? _callsOfName(String name, AstNode scope) {
    final uses = _Uses(name);
    scope.accept(uses);
    return uses.asValue ? null : uses.calls;
  }

  /// The calls of the method [name] in [unit].
  static List<MethodInvocation> _callsOf(String name, CompilationUnit unit) {
    final calls = _Calls(name);
    unit.accept(calls);
    return calls.found;
  }

  /// The texts of the constant [name] ("name" or "Class.name"): of this file
  /// first, else the only one of that name in the sources.
  Set<String>? _ofConstant(String name, String path, Set<Object> asked) {
    if (known['$path:$name'] case final text?) return {text};
    final here = _constantsIn(path)[name];
    if (here != null) {
      return asked.contains(here) ? null : _values(here, path, {...asked, here});
    }
    final words = name.split('.');
    // "row.id" is a value of an object, never a constant.
    if (words.length > 1 && !words.first.startsWith(RegExp('_?[A-Z]'))) return null;
    final elsewhere = [
      for (final other in _textConstants[words.last] ?? const <String>{})
        if (other != path)
          if (_constantsIn(other)[name] case final found?) (other, found),
    ];
    if (elsewhere.length != 1) return null;
    final (other, found) = elsewhere.single;
    return asked.contains(found) ? null : _values(found, other, {...asked, found});
  }

  /// The files that give a text to each name, by a quick look at their text: only
  /// those are parsed in the search for a constant. One that is put together in
  /// another way is not found, and its read is reported.
  late final Map<String, Set<String>> _textConstants = () {
    final files = <String, Set<String>>{};
    for (final MapEntry(key: path, value: text) in sources.entries) {
      for (final m in RegExp(r'''\b(\w+)\s*=\s*['"]''').allMatches(text)) {
        (files[m.group(1)!] ??= {}).add(path);
      }
    }
    return files;
  }();

  final _constants = <String, Map<String, Expression>>{};

  /// The constants of the file at [path]: those of the file by their name, those
  /// of a class by "Class.name" and, for its own methods, by the name alone.
  Map<String, Expression> _constantsIn(String path) => _constants[path] ??= () {
    final found = <String, Expression>{};
    void take(VariableDeclarationList list, [String? owner]) {
      if (!list.isConst && !list.isFinal) return;
      for (final v in list.variables) {
        final value = v.initializer;
        if (value == null) continue;
        if (owner != null) found['$owner.${v.name.lexeme}'] = value;
        found.putIfAbsent(v.name.lexeme, () => value);
      }
    }

    for (final d in _unit(path).declarations) {
      if (d is TopLevelVariableDeclaration) take(d.variables);
      if (d is ClassDeclaration) {
        for (final f in d.body.members.whereType<FieldDeclaration>()) {
          take(f.fields, d.namePart.typeName.lexeme);
        }
      }
    }
    return found;
  }();
}

/// The calls of one method, by its name.
class _Calls extends RecursiveAstVisitor<void> {
  _Calls(this.name);
  final String name;
  final found = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == name) found.add(node);
    super.visitMethodInvocation(node);
  }
}

/// How one function is used: its calls, and whether it is handed on as a value,
/// where its calls are out of sight.
class _Uses extends RecursiveAstVisitor<void> {
  _Uses(this.name);
  final String name;
  final calls = <ArgumentList>[];
  bool asValue = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name != name) return;
    final parent = node.parent;
    if (parent is MethodInvocation && identical(parent.methodName, node)) {
      calls.add(parent.argumentList);
    } else {
      asValue = true;
    }
  }
}

/// The functions and methods of a file with one name.
class _Functions extends RecursiveAstVisitor<void> {
  _Functions(this.name);
  final String name;
  final found = <(FormalParameterList?, FunctionBody)>[];

  /// The functions called [name] under [root], with their parameters and body.
  static List<(FormalParameterList?, FunctionBody)> named(String name, AstNode root) {
    final functions = _Functions(name);
    root.accept(functions);
    return functions.found;
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.name.lexeme == name) found.add((node.functionExpression.parameters, node.functionExpression.body));
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == name) found.add((node.parameters, node.body));
    super.visitMethodDeclaration(node);
  }
}
