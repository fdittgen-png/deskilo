// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5219 -- the nested surfaces of the app: every place a page opens something on top of itself (a task, a sheet, a
// dialog, a choice menu, a picker), found in the syntax tree of lib, each under a key that survives a moved line.
// test/lint/nested_surfaces_test.dart holds the inventory against docs/testing/nested_surfaces.json; this file only
// finds and names, it decides nothing.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// The kit's openers of a surface (lib/core/ui): a call of one of them outside its own definition is a surface.
const surfaceLaunchers = {
  'showTask',
  'showLongTask',
  'showTaskSurface',
  'showAppFormSheet',
  'showScopedFormSheet',
  'showAppSheet',
  'showAppDialog',
  'showChoiceMenu',
  'showMenu',
  'showAppDatePicker',
  'showAppDateRangePicker',
  'showAppTimePicker',
};

/// One call of a launcher. Its [key] is the file and what opens what (`path::launcher>Builds`, `>inline` when the body
/// is written in the call): it survives a moved line and a renamed method, and several calls of one kind in a file
/// share it. [where] is the member the call is written in, for a reader. [builds] is the first widget of the app (declared
/// outside lib/core) the body builds; [opener] the public top-level function (or `Class.member`, static) the call is
/// written in: a test that names either reaches the surface.
class NestedSurface {
  const NestedSurface({required this.path, required this.where, required this.launcher, this.builds, this.opener});

  final String path;
  final String where;
  final String launcher;
  final String? builds;
  final String? opener;

  String get key => '$path::$launcher>${builds ?? 'inline'}';

  /// The ledger the surface belongs to: the feature (`lib/features/<f>`), or app, or core.
  String get module {
    final parts = path.split('/');
    return parts[1] == 'features' ? parts[2] : parts[1];
  }

  /// The names a test may call to reach the surface: what it builds when public, and its public opener.
  Iterable<String> get testNames => [
    if (builds != null && !builds!.startsWith('_')) builds!,
    ?opener,
  ];
}

/// The hand-written Dart files of lib, as repository-relative paths with forward slashes, sorted.
List<String> libSources(String root) {
  final lib = Directory('$root/lib');
  final paths = [
    for (final f in lib.listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.endsWith('.freezed.dart') &&
          !f.path.contains('/lib/l10n/'))
        f.path.substring(root.length + 1).replaceAll(r'\', '/'),
  ]..sort();
  return paths;
}

/// The widget classes and widget functions declared in [sources] (path -> code) outside lib/core: a public name
/// anywhere, a private one in its own file only.
({Set<String> public, Map<String, Set<String>> private}) appDeclarations(Map<String, String> sources) {
  final public = <String>{};
  final private = <String, Set<String>>{};
  for (final MapEntry(key: path, value: code) in sources.entries) {
    if (path.startsWith('lib/core/')) continue;
    for (final m in _declared.allMatches(code)) {
      final name = m.group(1) ?? m.group(2)!;
      if (name.startsWith('_')) {
        (private[path] ??= {}).add(name);
      } else {
        public.add(name);
      }
    }
  }
  return (public: public, private: private);
}

final _declared = RegExp(r'^(?:(?:abstract\s+|final\s+|base\s+)?class\s+(\w+)|Widget\s+(\w+)\s*\()', multiLine: true);

/// The surfaces opened in [code] of [path]. [declared] answers whether a name is a widget of the app.
List<NestedSurface> surfacesIn(String path, String code, bool Function(String name) declared) {
  final unit = parseString(content: code, throwIfDiagnostics: false).unit;
  final finder = _Finder(path, declared);
  unit.accept(finder);
  return finder.found;
}

/// Every surface of lib under [root].
List<NestedSurface> scanNestedSurfaces(String root) {
  final sources = {for (final p in libSources(root)) p: File('$root/$p').readAsStringSync()};
  final names = appDeclarations(sources);
  return [
    for (final MapEntry(key: path, value: code) in sources.entries)
      ...surfacesIn(
        path,
        code,
        (name) => name.startsWith('_') ? (names.private[path]?.contains(name) ?? false) : names.public.contains(name),
      ),
  ];
}

class _Finder extends RecursiveAstVisitor<void> {
  _Finder(this.path, this.declared);

  final String path;
  final bool Function(String name) declared;
  final found = <NestedSurface>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    if (node.target == null && surfaceLaunchers.contains(name)) _add(node, name);
    super.visitMethodInvocation(node);
  }

  void _add(MethodInvocation node, String launcher) {
    final (owner, member, opener) = _enclosing(node);
    // The kit's own launchers call one another inside their definitions: those calls are the kit, not a surface.
    if (owner == null && surfaceLaunchers.contains(member)) return;
    final builds = _builtWidget(launcher, node.argumentList);
    found.add(
      NestedSurface(
        path: path,
        where: owner == null ? member : '$owner.$member',
        launcher: launcher,
        builds: builds,
        opener: opener,
      ),
    );
  }

  /// The class (or null at the top level), the member the call is written in, and what a test calls to open it: the
  /// public top-level function around it, or `Class.member` for a public static member of a public class.
  (String?, String, String?) _enclosing(AstNode node) {
    String? owner;
    String? member;
    var static = false;
    for (AstNode? n = node.parent; n != null; n = n.parent) {
      switch (n) {
        case MethodDeclaration(:final name, :final isStatic) when member == null:
          member = name.lexeme;
          static = isStatic;
        case ConstructorDeclaration(:final name) when member == null:
          member = name?.lexeme ?? 'new';
        case FunctionDeclaration(:final name) when n.parent is CompilationUnit:
          member ??= name.lexeme;
        case VariableDeclaration(:final name) when member == null && n.parent?.parent is FieldDeclaration:
          member = name.lexeme;
        case VariableDeclaration(:final name) when member == null && n.parent?.parent is TopLevelVariableDeclaration:
          member = name.lexeme;
        case ClassDeclaration(:final namePart):
          owner = namePart.typeName.lexeme;
        case MixinDeclaration(:final name):
          owner = name.lexeme;
        case ExtensionDeclaration(:final name):
          owner = name?.lexeme ?? 'extension';
        case EnumDeclaration(:final namePart):
          owner = namePart.typeName.lexeme;
      }
    }
    final public = member != null && !member.startsWith('_');
    final opener = switch (owner) {
      null when public => member,
      final o? when public && static && !o.startsWith('_') => '$o.$member',
      _ => null,
    };
    return (owner, member ?? 'top', opener);
  }

  /// The first widget of the app the surface's body builds, in reading order: its `builder`, or the form a form-sheet
  /// opener is given. A picker or a menu builds nothing of the app.
  String? _builtWidget(String launcher, ArgumentList arguments) {
    final body = switch (launcher) {
      'showAppFormSheet' || 'showScopedFormSheet' => arguments.arguments.where((a) => a is! NamedArgument).skip(1).firstOrNull,
      _ => arguments.arguments.whereType<NamedArgument>().where((a) => a.name.lexeme == 'builder').firstOrNull,
    };
    if (body == null) return null;
    final collector = _Built(declared);
    body.accept(collector);
    return collector.first;
  }
}

class _Built extends RecursiveAstVisitor<void> {
  _Built(this.declared);

  final bool Function(String name) declared;
  String? first;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    if (first == null && node.target == null && declared(name)) first = name;
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final name = node.constructorName.type.name.lexeme;
    if (first == null && declared(name)) first = name;
    super.visitInstanceCreationExpression(node);
  }
}
