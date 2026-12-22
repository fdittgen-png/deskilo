// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The index the surface manifest is resolved from, read from the syntax tree of lib: every top-level declaration,
// which names each declaration uses, every launch site of a surface, and every route with the widgets its builder
// makes. Names are matched as the nested-surfaces scan matches them (a public name anywhere in lib, a private one in
// its own file), without the analyzer's element resolution: resolving the 4000 files of lib costs minutes, and a lint
// that runs on every push cannot pay that. What a name cannot settle is left for manifest.dart to call unresolved.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../nested_surfaces/scan.dart'
    show builtWidget, enclosingMember, surfaceLaunchers;

/// Launchers beyond the nested-surfaces scan: the modal gate itself and the platform's file dialogs.
const extraLaunchers = {
  'openModal',
  'openFile',
  'openFiles',
  'getSaveLocation',
  'getDirectoryPath',
};

/// The kit's row of tabs. It opens nothing over the page, but each tab holds content a page-level screenshot never shows,
/// so every place that builds one is a site of its own, reached by its tabs.
const tabBars = {'AppTabBar'};

/// Providers whose value opens a platform picker: a read of one is a launch site.
const pickerSeams = {'filePickerProvider'};

/// The route constructors whose builder makes a page, and the shells whose builder wraps every page in them.
const _routeMakers = {'GoRoute', 'PageSpec'};
const _shellMakers = {'ShellRoute', 'StatefulShellRoute'};

/// Widgets and arguments that say a surface is opened from the keyboard, or from a context menu.
const _keyboardMarks = {
  'CallbackShortcuts',
  'Shortcuts',
  'Actions',
  'CallbackAction',
  'bindings',
  'onKeyEvent',
};
const _contextMarks = {
  'onSecondaryTap',
  'onSecondaryTapUp',
  'onSecondaryTapDown',
  'onLongPress',
  'onLongPressStart',
  'PopupMenuItem',
  'MenuItemButton',
};

/// One call that opens a surface over a page.
class LaunchSite {
  LaunchSite({
    required this.path,
    required this.where,
    required this.launcher,
    required this.builds,
    required this.trigger,
    required this.owner,
    required this.nestedIn,
    required this.features,
    required this.topMember,
  });

  final String path;

  /// `Class.member`, or the top-level member, the call is written in.
  final String where;
  final String launcher;

  /// The first widget of the app the surface builds, when the scan can name it.
  final String? builds;

  /// What opens it: `keyboard`, `context`, `inline`, the nearest `on…` callback, or `code`.
  final String trigger;

  /// The top-level declaration (`path::Name`) the call is written in.
  final String? owner;

  /// The index of the launch site whose arguments this call is written in, when it is opened from inside another.
  final int? nestedIn;

  /// The workspace features the member around the call names: the guards a walk has to switch on.
  final Set<String> features;

  /// The top-level member name the call sits in, to tell a kit launcher's own body.
  final String? topMember;
}

/// One route of the router: its full path when the syntax names it, and its guard.
class RouteNode {
  RouteNode({required this.path, required this.shell, required this.file});

  /// The full pattern (`/money/purchases/doc/:id`), or `?<source>` when the path is not a constant.
  final String path;

  /// A shell route: its builder wraps every page of its branches.
  final bool shell;
  final String file;
  final features = <String>{};
  final permissions = <String>{};
}

/// The whole index of lib.
class SurfaceIndex {
  /// Top-level declarations: `path::Name`.
  final declarations = <String>{};
  final _public = <String, Set<String>>{};

  /// Who uses what: an owner (`decl:path::Name`, `site:i`, `route:i`) to the declarations it names.
  final uses = <String, Set<String>>{};
  final sites = <LaunchSite>[];
  final routes = <RouteNode>[];

  /// A state class (`path::_FooState`) to the widget it is the state of (`Foo`).
  final states = <String, String>{};

  /// The launchers the kit adds (lib/core): public functions and widgets whose body opens a surface.
  final kitLaunchers = <String>{};

  /// A public member of a named extension to the extensions (`path::Name`) that declare it: `run.exportDatev()`
  /// uses the extension, which a plain name never says.
  final extensionMembers = <String, Set<String>>{};

  /// How a member is reached (`path::Class.member` -> `keyboard`, `onPressed`, ...): a launch written in a method
  /// takes the triggers of the places that name the method.
  final memberTriggers = <String, Set<String>>{};

  /// The declarations (`path::Name`) a call written in [owner]'s file under [name] can mean.
  Iterable<String> resolve(String name, String path) => name.startsWith('_')
      ? [if (declarations.contains('$path::$name')) '$path::$name']
      : _public[name] ?? const [];
}

/// Builds the index from [sources] (repository path -> code). [routesConstants] are `Routes.x` paths by name,
/// [rulePatterns] the patterns of the route table, and [isWidget] names a widget of the app as the nested-surfaces
/// scan does, so a row's `>Builds` is the one that scan's key carries.
SurfaceIndex indexSources(
  Map<String, String> sources,
  Map<String, String> routesConstants, {
  required Set<String> rulePatterns,
  required bool Function(String name, String path) isWidget,
}) {
  final index = SurfaceIndex();
  // Each file is parsed once per pass and dropped: holding the trees of all of lib at once costs gigabytes.
  CompilationUnit parse(String path) => parseString(
    content: sources[path]!,
    path: '/$path',
    throwIfDiagnostics: false,
  ).unit;
  final constants = <String, String>{
    ...{for (final e in routesConstants.entries) 'Routes.${e.key}': e.value},
  };
  final calls = <String, Set<String>>{};
  for (final path in sources.keys) {
    for (final d in parse(path).declarations) {
      final name = _declName(d);
      if (name == null) continue;
      index.declarations.add('$path::$name');
      if (!name.startsWith('_')) {
        (index._public[name] ??= {}).add('$path::$name');
      }
      final provider = _providerName(d, name);
      if (provider != null) {
        (index._public[provider] ??= {}).add('$path::$name');
      }
      final widget = _stateOf(d);
      if (widget != null) index.states['$path::$name'] = widget;
      final collector = _Calls();
      d.accept(collector);
      calls['$path::${_stateOf(d) ?? name}'] = {
        ...?calls['$path::${_stateOf(d) ?? name}'],
        ...collector.names,
      };
      _collectConstants(d, constants);
      if (d is ExtensionDeclaration && d.name != null) {
        for (final m in d.body.members.whereType<MethodDeclaration>()) {
          if (!m.name.lexeme.startsWith('_')) {
            (index.extensionMembers[m.name.lexeme] ??= {}).add('$path::$name');
          }
        }
      }
    }
  }
  _kitLaunchers(index, calls);
  final launchers = {
    ...surfaceLaunchers,
    ...extraLaunchers,
    ...tabBars,
    ...index.kitLaunchers,
  };
  for (final path in sources.keys) {
    parse(path).accept(
      _Indexer(index, path, launchers, constants, rulePatterns, isWidget),
    );
  }
  return index;
}

/// The launchers of the kit: a public function or widget of lib/core whose body (its state's included) calls a
/// launcher, until no more are found. A field that opens a picker (`DateField`) is one: each place that builds it
/// is a launch site, and the picker inside it is the kit, not a row of its own.
void _kitLaunchers(SurfaceIndex index, Map<String, Set<String>> calls) {
  final known = {...surfaceLaunchers, ...extraLaunchers, ...pickerSeams};
  for (var grew = true; grew;) {
    grew = false;
    for (final MapEntry(:key, value: names) in calls.entries) {
      final name = key.substring(key.indexOf('::') + 2);
      // The demo's pages under lib/core/demo are surfaces of the product, not the kit's building blocks.
      final kit =
          key.startsWith('lib/core/') && !key.startsWith('lib/core/demo/');
      if (!kit || name.startsWith('_') || known.contains(name)) continue;
      if (names.any(known.contains)) {
        known.add(name);
        index.kitLaunchers.add(name);
        grew = true;
      }
    }
  }
}

String? _declName(CompilationUnitMember d) => switch (d) {
  ClassDeclaration(:final namePart) => namePart.typeName.lexeme,
  FunctionDeclaration(:final name) => name.lexeme,
  MixinDeclaration(:final name) => name.lexeme,
  EnumDeclaration(:final namePart) => namePart.typeName.lexeme,
  // An unnamed extension adds members to its type: its body counts as that type's when the type is declared here.
  ExtensionDeclaration(:final name, :final onClause) =>
    name?.lexeme ??
        switch (onClause?.extendedType) {
          final NamedType t => t.name.lexeme,
          _ => null,
        },
  TopLevelVariableDeclaration(:final variables) =>
    variables.variables.first.name.lexeme,
  _ => null,
};

/// The provider generated for a declaration marked `@riverpod`: `saver` is read as `saverProvider`. The generated file
/// is not a source of the index, so without this name the walk up from what a provider opens would end at the provider.
String? _providerName(CompilationUnitMember d, String name) {
  final marked = d.metadata.any((a) => a.name.name.toLowerCase() == 'riverpod');
  if (!marked || name.startsWith('_')) return null;
  return '${name[0].toLowerCase()}${name.substring(1)}Provider';
}

/// The widget a `State<W>` class is the state of: its body counts as the widget's.
String? _stateOf(CompilationUnitMember d) {
  if (d is! ClassDeclaration) return null;
  final superclass = d.extendsClause?.superclass;
  if (superclass == null || !superclass.name.lexeme.endsWith('State')) {
    return null;
  }
  final argument = superclass.typeArguments?.arguments.firstOrNull;
  return argument is NamedType ? argument.name.lexeme : null;
}

/// The string constants a route path may name: top-level `const x = '/p'` and an enum value's one path literal
/// (`MeTab.home` with `'/me'`), read as `E.v.path`.
void _collectConstants(CompilationUnitMember d, Map<String, String> constants) {
  if (d is TopLevelVariableDeclaration && d.variables.isConst) {
    for (final v in d.variables.variables) {
      final init = v.initializer;
      if (init is SimpleStringLiteral) constants[v.name.lexeme] = init.value;
    }
  }
  if (d is ClassDeclaration) {
    for (final f in d.body.members.whereType<FieldDeclaration>()) {
      if (!f.isStatic || !f.fields.isConst) continue;
      for (final v in f.fields.variables) {
        final init = v.initializer;
        if (init is SimpleStringLiteral) {
          constants['${d.namePart.typeName.lexeme}.${v.name.lexeme}'] =
              init.value;
        }
      }
    }
  }
  if (d is EnumDeclaration) {
    for (final c in d.body.constants) {
      final paths = [
        for (final a
            in c.arguments?.argumentList.arguments ?? const <Argument>[])
          if (a.argumentExpression case SimpleStringLiteral(:final value)
              when value.startsWith('/'))
            value,
      ];
      if (paths.length == 1) {
        constants['${d.namePart.typeName.lexeme}.${c.name.lexeme}.path'] =
            paths.single;
      }
    }
  }
}

/// The names a declaration calls or makes: what decides whether it is a launcher of the kit.
class _Calls extends RecursiveAstVisitor<void> {
  final names = <String>{};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target == null) names.add(node.methodName.name);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    names.add(node.constructorName.type.name.lexeme);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (pickerSeams.contains(node.name)) names.add(node.name);
    super.visitSimpleIdentifier(node);
  }
}

/// The name a call makes or invokes without a target: `Foo(…)`, `const Foo(…)`, `showTask(…)`.
String? _callee(AstNode node) => switch (node) {
  MethodInvocation(target: null, :final methodName) => methodName.name,
  InstanceCreationExpression(:final constructorName) =>
    constructorName.type.name.lexeme,
  _ => null,
};

class _Indexer extends RecursiveAstVisitor<void> {
  _Indexer(
    this.index,
    this.path,
    this.launchers,
    this.constants,
    this.rulePatterns,
    this.isWidget,
  );

  final SurfaceIndex index;
  final String path;
  final Set<String> launchers;
  final Map<String, String> constants;
  final Set<String> rulePatterns;
  final bool Function(String name, String path) isWidget;

  /// Who the names read now belong to: a declaration, a launch site's arguments, or a route's builder.
  final _owners = <String>[];

  /// The full paths of the routes around the one being read, for a child's relative path.
  final _routePaths = <String>[];
  final _siteStack = <int>[];

  /// The names the file imports a library under (`import '...' as impl`): `impl.save()` calls a declaration of that
  /// library, not a member of an object.
  final _prefixes = <String>{};

  /// Whether [node] names an imported library rather than an object.
  bool _isPrefix(AstNode node) =>
      node is SimpleIdentifier && _prefixes.contains(node.name);

  void _use(String name) {
    if (_owners.isEmpty) return;
    for (final d in index.resolve(name, path)) {
      (index.uses[_owners.last] ??= {}).add(d);
    }
  }

  @override
  void visitCompilationUnit(CompilationUnit node) {
    for (final d in node.directives.whereType<ImportDirective>()) {
      if (d.prefix case final prefix?) _prefixes.add(prefix.name);
    }
    for (final d in node.declarations) {
      final name = _declName(d);
      if (name == null) continue;
      _owners.add('decl:$path::$name');
      d.accept(this);
      _owners.removeLast();
    }
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target is SimpleIdentifier && _shellMakers.contains(target.name)) {
      return _route(node, node.argumentList, shell: true);
    }
    // `AppTabBar.bottom(...)` builds the same row of tabs as the constructor, sized for a bar.
    if (target is SimpleIdentifier && tabBars.contains(target.name)) {
      return _call(node, target.name, node.argumentList, isTargeted: false);
    }
    _call(
      node,
      node.methodName.name,
      node.argumentList,
      isTargeted: target != null && !_isPrefix(target),
    );
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _call(
      node,
      node.constructorName.type.name.lexeme,
      node.argumentList,
      isTargeted: false,
    );
  }

  void _call(
    AstNode node,
    String name,
    ArgumentList arguments, {
    required bool isTargeted,
  }) {
    if (!isTargeted && _routeMakers.contains(name)) {
      return _route(node, arguments, shell: false);
    }
    if (!isTargeted && _shellMakers.contains(name)) {
      return _route(node, arguments, shell: true);
    }
    if (!isTargeted) _use(name);
    if (isTargeted || !launchers.contains(name)) {
      return node.visitChildren(this);
    }
    final site = _site(
      node,
      name,
      builtWidget(name, arguments, (n) => isWidget(n, path)),
    );
    _owners.add('site:$site');
    _siteStack.add(site);
    node.visitChildren(this);
    _siteStack.removeLast();
    _owners.removeLast();
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final parent = node.parent;
    // A member read through a target (`x.name`) names that member, not a top-level declaration of the same name.
    final selected =
        (parent is PrefixedIdentifier &&
            parent.identifier == node &&
            !_isPrefix(parent.prefix)) ||
        (parent is PropertyAccess && parent.propertyName == node) ||
        (parent is MethodInvocation && parent.methodName == node);
    if (!selected) {
      _use(node.name);
      if (pickerSeams.contains(node.name)) _site(node, node.name, null);
    } else {
      for (final d in index.extensionMembers[node.name] ?? const <String>{}) {
        if (_owners.isNotEmpty) (index.uses[_owners.last] ??= {}).add(d);
      }
    }
    // A member named inside its own class (`onPressed: _open`, `_open()`): how that member is reached.
    if (!selected || (parent is MethodInvocation && parent.target == null)) {
      final (owner, _, _) = enclosingMember(node);
      final trigger = _trigger(node);
      if (owner != null && trigger != 'code') {
        (index.memberTriggers['$path::$owner.${node.name}'] ??= {}).add(
          trigger,
        );
      }
    }
  }

  @override
  void visitNamedType(NamedType node) {
    // A type in a constructor reference (`Foo.new`) makes the widget, and a superclass or a mixin brings its body
    // into the class; a type annotation does not use it.
    final parent = node.parent;
    if (parent?.parent is ConstructorReference ||
        parent is WithClause ||
        parent is ExtendsClause) {
      _use(node.name.lexeme);
    }
    super.visitNamedType(node);
  }

  int _site(AstNode node, String launcher, String? builds) {
    final (owner, member, _) = enclosingMember(node);
    final top = _owners.firstOrNull?.substring('decl:'.length);
    index.sites.add(
      LaunchSite(
        path: path,
        where: owner == null ? member : '$owner.$member',
        launcher: launcher,
        builds: builds,
        trigger:
            index.kitLaunchers.contains(launcher) &&
                launcher[0].toUpperCase() == launcher[0]
            ? 'inline'
            : _trigger(node),
        owner: top,
        nestedIn: _siteStack.lastOrNull,
        features: _features(node),
        topMember: index.states[top] ?? top?.substring(top.indexOf('::') + 2),
      ),
    );
    return index.sites.length - 1;
  }

  /// A route: its builder's names belong to it, its children join its path, and its redirect names its guard.
  void _route(AstNode node, ArgumentList arguments, {required bool shell}) {
    final named = {
      for (final a in arguments.arguments.whereType<NamedArgument>())
        a.name.lexeme: a.argumentExpression,
    };
    final pathExpression = shell
        ? null
        : named['path'] ??
              arguments.arguments
                  .where((a) => a is! NamedArgument)
                  .firstOrNull
                  ?.argumentExpression;
    final own = shell ? '' : _pathOf(pathExpression);
    // A page spec the router does not register opens over the page that calls it: it is no route, and what it builds
    // belongs to the declaration it is written in.
    if (_callee(node) == 'PageSpec' && !rulePatterns.contains(own)) {
      return node.visitChildren(this);
    }
    final full =
        shell ||
            own.startsWith('/') ||
            own.startsWith('?') ||
            _routePaths.isEmpty
        ? own
        : '${_routePaths.last == '/' ? '' : _routePaths.last}/$own';
    final route = RouteNode(path: full, shell: shell, file: path);
    index.routes.add(route);
    final redirect = named['redirect'];
    if (redirect != null) {
      final guard = _Guard();
      redirect.accept(guard);
      route.features.addAll(guard.features);
      route.permissions.addAll(guard.permissions);
    }
    _owners.add('route:${index.routes.length - 1}');
    if (!shell) _routePaths.add(full);
    node.visitChildren(this);
    if (!shell) _routePaths.removeLast();
    _owners.removeLast();
  }

  String _pathOf(Expression? e) {
    final text = switch (e) {
      SimpleStringLiteral(:final value) => value,
      final StringInterpolation i => _interpolated(i),
      final Identifier i => constants[i.toSource()],
      final PropertyAccess p => constants[p.toSource()],
      _ => null,
    };
    if (text == null) return '?${e?.toSource() ?? 'no path'}';
    final query = text.indexOf('?');
    return query < 0 ? text : text.substring(0, query);
  }

  /// A path written with constants in it (`':$_orderIdParam'`), when every one of them is a known constant.
  String? _interpolated(StringInterpolation i) {
    final out = StringBuffer();
    for (final e in i.elements) {
      final part = switch (e) {
        InterpolationString(:final value) => value,
        InterpolationExpression(:final expression) =>
          constants[expression.toSource()],
      };
      if (part == null) return null;
      out.write(part);
    }
    return out.toString();
  }

  /// How the call is reached: a shortcut or a context menu anywhere above it wins over the nearest `on…` callback.
  String _trigger(AstNode node) {
    String? nearest;
    for (
      AstNode? n = node.parent;
      n != null && n is! CompilationUnitMember;
      n = n.parent
    ) {
      final mark = n is NamedArgument ? n.name.lexeme : _callee(n);
      if (mark == null) continue;
      if (_keyboardMarks.contains(mark)) return 'keyboard';
      if (_contextMarks.contains(mark)) return 'context';
      if (nearest == null && n is NamedArgument && mark.startsWith('on')) {
        nearest = mark;
      }
    }
    return nearest ?? 'code';
  }

  /// The `WorkspaceFeature.x` the member around [node] names.
  Set<String> _features(AstNode node) {
    AstNode? member = node;
    while (member != null &&
        member is! MethodDeclaration &&
        member is! FunctionDeclaration) {
      member = member.parent;
    }
    final guard = _Guard();
    member?.accept(guard);
    return guard.features;
  }
}

/// The features and permissions an expression names.
class _Guard extends RecursiveAstVisitor<void> {
  final features = <String>{};
  final permissions = <String>{};

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    switch (node.prefix.name) {
      case 'WorkspaceFeature':
        features.add(node.identifier.name);
      case 'WorkspacePermission' || '_P':
        permissions.add(node.identifier.name);
    }
    super.visitPrefixedIdentifier(node);
  }
}
