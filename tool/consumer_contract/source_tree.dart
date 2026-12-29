// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Dart files of one tree (today's, or the tree of a release tag) by what
// they declare: which file declares a class or a function, what a file can see
// through its imports, and the parsed file itself when it is asked for. By
// syntax alone: nothing is resolved, so an old tree needs no packages.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// One declaration with a name at the top of a file.
class Declared {
  Declared(this.path, this.name, this.node);

  /// The file, relative to the root of the tree.
  final String path;
  final String name;

  /// A type, a function, or one variable of a top-level declaration.
  final AstNode node;

  /// What tells this declaration from every other one of the tree.
  String get key => '$path#$name';
}

/// A class, mixin, enum or extension with its members by name.
class DeclaredType extends Declared {
  DeclaredType(super.path, super.name, super.node) {
    for (final m in _members(node)) {
      switch (m) {
        case MethodDeclaration():
          (m.isSetter ? setters : methods)[m.name.lexeme] = m;
        case ConstructorDeclaration():
          constructors[m.name?.lexeme ?? ''] = m;
        case FieldDeclaration():
          for (final v in m.fields.variables) {
            fields[v.name.lexeme] = v;
          }
        default:
      }
    }
  }

  /// Methods and getters; an operator stands under its sign.
  final Map<String, MethodDeclaration> methods = {};
  final Map<String, MethodDeclaration> setters = {};

  /// The unnamed constructor stands under the empty name.
  final Map<String, ConstructorDeclaration> constructors = {};
  final Map<String, VariableDeclaration> fields = {};

  /// The declared type of the field [name], if it has one.
  TypeAnnotation? fieldType(String name) =>
      (fields[name]?.parent as VariableDeclarationList?)?.type;

  /// The types whose members this one has too, nearest first.
  Iterable<NamedType> get parents => switch (node) {
    final ClassDeclaration c => [
      ...?c.withClause?.mixinTypes.reversed,
      ?c.extendsClause?.superclass,
      ...?c.implementsClause?.interfaces,
    ],
    final MixinDeclaration m => [
      ...?m.onClause?.superclassConstraints,
      ...?m.implementsClause?.interfaces,
    ],
    final EnumDeclaration e => [
      ...?e.withClause?.mixinTypes.reversed,
      ...?e.implementsClause?.interfaces,
    ],
    _ => const [],
  };

  static Iterable<ClassMember> _members(AstNode node) => switch (node) {
    final ClassDeclaration c => c.body.members,
    final MixinDeclaration m => m.body.members,
    final EnumDeclaration e => e.body.members,
    final ExtensionDeclaration e => e.body.members,
    final ExtensionTypeDeclaration e => e.body.members,
    _ => const [],
  };
}

/// What one file says about itself: enough to look names up without keeping
/// its syntax tree.
class _FileNames {
  final Set<String> names = {};
  final List<String> imports = [];
  final List<String> exports = [];

  /// The library this file is a part of; the file itself otherwise.
  late String library;
}

/// The files of one tree. [add] tells it the names of a file; [unit] parses a
/// file again when its text is needed, so that a tree of some thousand files
/// is never held as a whole.
class SourceTree {
  SourceTree(this._read);

  /// The text of the file at a path relative to the root.
  final String Function(String path) _read;

  final Map<String, _FileNames> _files = {};
  final Map<String, List<String>> _declaredIn = {};
  final Map<String, List<String>> _childrenOf = {};
  final Map<String, List<(String, String)>> _extensionsWith = {};
  final Map<String, Set<String>> _giving = {};
  final Map<String, CompilationUnit> _units = {};
  final Map<String, Map<String, Declared>> _declarations = {};
  final Map<String, Set<String>> _visible = {};

  /// Every file that was added.
  Iterable<String> get paths => _files.keys;

  /// Notes the names, imports and parts of the file at [path].
  void add(String path, CompilationUnit unit) {
    final file = _files.putIfAbsent(path, _FileNames.new)..library = path;
    for (final d in unit.directives) {
      final uri = switch (d) {
        UriBasedDirective() => d.uri.stringValue,
        PartOfDirective() => d.uri?.stringValue,
        _ => null,
      };
      if (uri == null) continue;
      final to = _resolve(path, uri);
      if (to == null) continue;
      switch (d) {
        case ImportDirective():
          file.imports.add(to);
        case ExportDirective():
          file.exports.add(to);
        case PartOfDirective():
          file.library = to;
        default:
      }
    }
    for (final (name, node) in _namesOf(unit)) {
      file.names.add(name);
      _declaredIn.putIfAbsent(name, () => []).add(path);
      for (final t in _typesOf(node)) {
        _giving.putIfAbsent(t, () => {}).add(name);
      }
      if (node is ExtensionDeclaration) {
        for (final m in node.body.members.whereType<MethodDeclaration>()) {
          _extensionsWith.putIfAbsent(m.name.lexeme, () => []).add((path, name));
        }
      } else if (node is! FunctionDeclaration && node is! VariableDeclaration) {
        for (final p in DeclaredType(path, name, node).parents) {
          _childrenOf.putIfAbsent(p.name.lexeme, () => []).add('$path#$name');
        }
      }
    }
  }

  /// The parsed file at [path].
  CompilationUnit unit(String path) => _units.putIfAbsent(
    path,
    () => parseString(content: _read(path), throwIfDiagnostics: false).unit,
  );

  /// The text of the file at [path].
  String text(String path) => _read(path);

  /// What the file at [path] declares, by name.
  Map<String, Declared> declarations(String path) =>
      _declarations.putIfAbsent(path, () {
        return {
          for (final (name, node) in _namesOf(unit(path)))
            name: node is FunctionDeclaration || node is VariableDeclaration
                ? Declared(path, name, node)
                : DeclaredType(path, name, node),
        };
      });

  /// What [name] means in the file at [from]: null when nothing the file can
  /// see declares it, or when two files it can see do.
  Declared? find(String name, String from) {
    final all = _declaredIn[name];
    if (all == null) return null;
    final seen = _visibleFrom(from);
    final inReach = [
      for (final p in all)
        if (seen.contains(p)) p,
    ];
    // The library's own declaration hides an imported one.
    final own = inReach.where((p) => _library(p) == _library(from)).toList();
    final hits = own.isNotEmpty ? own : inReach;
    return hits.length == 1 ? declarations(hits.single)[name] : null;
  }

  /// The extension seen from [from] that declares [member], when it is one.
  DeclaredType? extensionWith(String member, String from) {
    final seen = _visibleFrom(from);
    final hits = {
      for (final (path, name) in _extensionsWith[member] ?? const <(String, String)>[])
        if (seen.contains(path)) (path, name),
    };
    if (hits.length != 1) return null;
    final (path, name) = hits.single;
    return declarations(path)[name] as DeclaredType?;
  }

  /// The types that extend, implement or mix in [type].
  Iterable<DeclaredType> childrenOf(DeclaredType type) sync* {
    for (final key in _childrenOf[type.name] ?? const <String>[]) {
      final [path, name] = key.split('#');
      if (find(type.name, path)?.path != type.path) continue;
      final child = declarations(path)[name];
      if (child is DeclaredType) yield child;
    }
  }

  /// The names by which another file can reach an object of [type]: the type,
  /// what it extends or implements, and the functions, variables and providers
  /// declared to give one.
  Set<String> waysTo(DeclaredType type) {
    final types = <String>{};
    void up(DeclaredType t) {
      if (!types.add(t.name)) return;
      for (final p in t.parents) {
        final d = find(p.name.lexeme, t.path);
        if (d is DeclaredType) up(d);
      }
    }

    up(type);
    return {...types, for (final t in types) ...?_giving[t]};
  }

  /// The types a function returns or a variable holds, as far as they are
  /// written down: `Provider<X>(…)` holds an X.
  static Iterable<String> _typesOf(AstNode node) sync* {
    Iterable<String> names(TypeAnnotation? t) sync* {
      if (t is! NamedType) return;
      yield t.name.lexeme;
      for (final a in t.typeArguments?.arguments ?? const <TypeAnnotation>[]) {
        yield* names(a);
      }
    }

    if (node is FunctionDeclaration) yield* names(node.returnType);
    if (node is! VariableDeclaration) return;
    yield* names((node.parent as VariableDeclarationList?)?.type);
    final made = node.initializer;
    if (made is! InvocationExpression) return;
    for (final a in made.typeArguments?.arguments ?? const <TypeAnnotation>[]) {
      yield* names(a);
    }
  }

  String _library(String path) => _files[path]?.library ?? path;

  /// The files whose declarations the file at [from] can name.
  Set<String> _visibleFrom(String from) =>
      _visible.putIfAbsent(_library(from), () {
        final lib = _library(from);
        final seen = <String>{lib};
        void open(String path) {
          if (!seen.add(path)) return;
          _files[path]?.exports.forEach(open);
        }

        _files[lib]?.imports.forEach(open);
        _files[lib]?.exports.forEach(open);
        return {
          ...seen,
          for (final e in _files.entries)
            if (e.value.library != e.key && seen.contains(e.value.library)) e.key,
        };
      });

  /// The file [uri] stands for when it is named in the file at [from]; null
  /// for a library of Dart, Flutter or another package.
  static String? _resolve(String from, String uri) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null || parsed.scheme == 'dart') return null;
    if (parsed.scheme == 'package') {
      final [package, ...rest] = parsed.pathSegments;
      final root = package == 'deskilo' ? 'lib' : 'packages/$package/lib';
      return '$root/${rest.join('/')}';
    }
    return Uri.parse(from).resolveUri(parsed).path;
  }

  static Iterable<(String, AstNode)> _namesOf(CompilationUnit unit) sync* {
    for (final d in unit.declarations) {
      switch (d) {
        case ClassDeclaration():
          yield (d.namePart.typeName.lexeme, d);
        case EnumDeclaration():
          yield (d.namePart.typeName.lexeme, d);
        case ExtensionTypeDeclaration():
          yield (d.namePart.typeName.lexeme, d);
        case MixinDeclaration():
          yield (d.name.lexeme, d);
        case ExtensionDeclaration():
          yield (d.name?.lexeme ?? 'extension@${d.offset}', d);
        case FunctionDeclaration():
          yield (d.name.lexeme, d);
        case TopLevelVariableDeclaration():
          for (final v in d.variables.variables) {
            yield (v.name.lexeme, v);
          }
        default:
      }
    }
  }
}
