// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'answer_walk.dart';

/// A member with the type that declares it, which may be a parent.
typedef _Member = (DeclaredType, MethodDeclaration);

/// Names, calls and constructors: what a name stands for in the tree, and
/// what running it gives.
extension _Calls on AnswerWalk {
  // --- names -------------------------------------------------------------

  Val _name(String name, _Frame f, int offset) {
    if (f.scope.knows(name)) return f.scope[name];
    final owner = f.owner;
    if (owner != null) {
      final own = f.self.isKnown ? _propertyOf(f.self, name, f, quiet: true) : _static(owner, name);
      if (own.isKnown) return _spelledHere(own, f, offset);
    }
    final d = tree.find(name, f.path);
    if (d == null || d is DeclaredType) return Val.none;
    if (d.node case final FunctionDeclaration fn) {
      final code = Code(fn, d.path, '${d.name} ${d.path}', asks: callers.contains(d.path));
      return fn.isGetter ? _run(code, Args()) : Val(code);
    }
    return _spelledHere(_variable(d.key, d.node as VariableDeclaration, d.path, null), f, offset);
  }

  Val _property(Expression target, String name, _Frame f, int offset) {
    final type = _typeNamed(target, f);
    if (type != null) {
      final d = tree.find(type, f.path);
      if (d is! DeclaredType) return Val.none;
      final value = _static(d, name);
      return value.isKnown ? _spelledHere(value, f, offset) : _tearOffOf(d, name);
    }
    if (target is SuperExpression) return _propertyOf(f.self, name, f);
    return _spelledHere(_propertyOf(_receiver(target, f), name, f), f, offset);
  }

  /// A constant is read where it is named: its text belongs to the class that
  /// uses it, and to that place when it is declared in another file.
  Val _spelledHere(Val value, _Frame f, int offset) {
    if (value.words.isEmpty) return value;
    var out = value.where((a) => a is! Words);
    for (final w in value.words) {
      final here = w.site.startsWith('${f.path}:');
      out |= Val(Words(w.text, here ? w.site : '${f.path}:$offset', f.reader));
    }
    return out;
  }

  /// The static field, getter or method [name] of [type].
  Val _static(DeclaredType type, String name) {
    final v = type.fields[name];
    if (v != null) return _variable('${type.key}.$name', v, type.path, type);
    final m = type.methods[name];
    if (m == null || !m.isStatic) return Val.none;
    final code = _codeOf((type, m), Val.none);
    return m.isGetter ? _run(code, Args()) : Val(code);
  }

  /// The value a variable is declared with, with what is assigned to it.
  Val _variable(String key, VariableDeclaration v, String path, DeclaredType? owner) {
    final type = (v.parent as VariableDeclarationList?)?.type;
    if (_fields.containsKey(key)) return _fields[key]!;
    if (!_fieldsRunning.add(key)) return Val.none;
    final f = _Frame(
      path,
      '${owner?.name ?? v.name.lexeme} $path',
      Scope(),
      self: owner == null ? Val.none : Val(Thing(owner)),
      owner: owner,
      asks: callers.contains(path),
    );
    final value = _as(_eval(v.initializer, f), type, f);
    _fieldsRunning.remove(key);
    // Whoever names a variable that holds a call can make the call.
    if (owner == null && value.holdsAsking) helpers.add(key);
    return _fields[key] = (_fields[key] ?? Val.none) | value;
  }

  /// The name of the type [e] stands for: `X` in `X.of(…)`, not a variable.
  String? _typeNamed(Expression e, _Frame f) {
    bool isType(String s) => RegExp(r'^_*[A-Z]').hasMatch(s);
    return switch (e) {
      SimpleIdentifier() when isType(e.name) && !f.scope.knows(e.name) => e.name,
      PrefixedIdentifier()
          when isType(e.identifier.name) && !isType(e.prefix.name) && !f.scope.knows(e.prefix.name) =>
        e.identifier.name,
      FunctionReference() => _typeNamed(e.function, f),
      TypeLiteral() => e.type.name.lexeme,
      _ => null,
    };
  }

  Val _receiver(Expression target, _Frame f) =>
      target.parent is CascadeExpression || _isCascaded(target) ? f.scope['..'] : _eval(target, f);

  static bool _isCascaded(Expression target) {
    final p = target.parent;
    return p is CascadeExpression && p.target == target;
  }

  // --- members -----------------------------------------------------------

  /// What runs when [name] is called on a [type]: its own or an inherited
  /// member; for a member without a body those of the types that have one.
  List<_Member> _membersOf(DeclaredType type, String name) {
    final seen = <String>{};
    var bodiless = false;
    _Member? up(DeclaredType t) {
      if (!seen.add(t.key)) return null;
      final m = t.methods[name];
      if (m != null) {
        if (m.body is! EmptyFunctionBody) return (t, m);
        bodiless = true;
      }
      for (final p in t.parents) {
        final d = tree.find(p.name.lexeme, t.path);
        final found = d is DeclaredType ? up(d) : null;
        if (found != null) return found;
      }
      return null;
    }

    final own = up(type);
    if (own != null || !bodiless) return [?own];
    return [
      for (final c in tree.childrenOf(type))
        if (c.methods[name] case final m? when m.body is! EmptyFunctionBody) (c, m),
    ];
  }

  (DeclaredType, VariableDeclaration)? _fieldOf(DeclaredType type, String name, [Set<String>? visited]) {
    final seen = visited ?? {};
    if (!seen.add(type.key)) return null;
    final v = type.fields[name];
    if (v != null) return (type, v);
    for (final p in type.parents) {
      final d = tree.find(p.name.lexeme, type.path);
      final found = d is DeclaredType ? _fieldOf(d, name, seen) : null;
      if (found != null) return found;
    }
    return null;
  }

  Code _codeOf(_Member m, Val self) => Code(
    m.$2,
    m.$1.path,
    '${m.$1.name} ${m.$1.path}',
    self: m.$2.isStatic
        ? Val.none
        : m.$1.node is ExtensionDeclaration || self.things.any((t) => t.type.key == m.$1.key || t.holdsAnswer)
        ? self
        : Val(Thing(m.$1)),
    owner: m.$1,
    asks: callers.contains(m.$1.path),
  );

  /// The value of `value.name`.
  Val _propertyOf(Val value, String name, _Frame f, {bool quiet = false}) {
    var out = Val.none;
    for (final a in value.atoms) {
      switch (a) {
        case Thing():
          final given = a.fields[name];
          if (given != null && given.isKnown) {
            out |= given;
            continue;
          }
          final members = _membersOf(a.type, name);
          for (final m in members) {
            final code = _codeOf(m, Val(a));
            out |= m.$2.isGetter ? _run(code, Args()) : Val(code);
          }
          if (members.isNotEmpty) continue;
          final field = _fieldOf(a.type, name);
          if (field != null) {
            out |= _variable('${field.$1.key}.$name', field.$2, field.$1.path, field.$1);
            continue;
          }
          final ext = quiet ? null : tree.extensionWith(name, f.path);
          final getter = ext?.methods[name];
          if (getter != null) {
            final code = _codeOf((ext!, getter), Val(a));
            out |= getter.isGetter ? _run(code, Args()) : Val(code);
          }
        case Box() when a.slots.containsKey(name):
          out |= a.slots[name]!;
        case Wire():
        case Box():
          out |= _coreProperty(a, name, f);
        default:
      }
    }
    return out;
  }

  // --- calls -------------------------------------------------------------

  Args _args(ArgumentList list, _Frame f) {
    final positional = <Val>[];
    final named = <String, Val>{};
    for (final a in list.arguments) {
      final value = _eval(a.argumentExpression, f);
      if (a is NamedArgument) {
        named[a.name.lexeme] = value;
      } else {
        positional.add(value);
      }
    }
    return Args(positional, named);
  }

  Val _invocation(MethodInvocation e, _Frame f) {
    final name = e.methodName.name;
    final target = e.realTarget;
    final args = _args(e.argumentList, f);
    if (target == null) {
      final code = _name(name, f, e.offset);
      if (code.holdsCode) return _runAll(code, args, f, name);
      final d = tree.find(name, f.path);
      if (d is DeclaredType) return _create(d, '', args, f);
      return _unknown(name, args, f);
    }
    final type = _typeNamed(target, f);
    if (type != null) return _onType(type, name, args, f);
    final on = e.isCascaded ? f.scope['..'] : target is SuperExpression ? _parentOf(f) : _eval(target, f);
    if (name == 'rpc' && !on.things.any((t) => _membersOf(t.type, name).isNotEmpty)) {
      return _serverCall(e, args, f);
    }
    if (!on.isKnown) return _onUnknown(e, name, args, f);
    // `rows.whereType<String>()` leaves no name to read.
    if (const {'whereType', 'cast'}.contains(name) &&
        (e.typeArguments?.arguments.every(AnswerWalk._isPlain) ?? false)) {
      _use(on);
      return Val.none;
    }
    var out = Val.none;
    for (final a in on.atoms) {
      out |= _onAtom(a, name, args, f);
    }
    return out;
  }

  /// `super`: the object as its parent sees it.
  Val _parentOf(_Frame f) {
    for (final p in f.owner?.parents ?? const <NamedType>[]) {
      final d = tree.find(p.name.lexeme, f.path);
      if (d is DeclaredType) return Val(Thing(d, f.self.things.firstOrNull?.fields ?? const {}));
    }
    return Val.none;
  }

  /// `Type.name(args)`: a named constructor or a static method.
  Val _onType(String type, String name, Args args, _Frame f) {
    final d = tree.find(type, f.path);
    if (d is! DeclaredType) return _unknown('$type.$name', args, f);
    if (d.constructors.containsKey(name)) return _create(d, name, args, f);
    final value = _static(d, name);
    return value.holdsCode ? _runAll(value, args, f, '$type.$name') : _unknown('$type.$name', args, f);
  }

  Val _onAtom(Atom a, String name, Args args, _Frame f) {
    if (a is Code) return name == 'call' ? _run(a, args) : Val.none;
    if (a is Words) return Val.none;
    if (a is Thing) {
      final members = _membersOf(a.type, name);
      if (members.isNotEmpty) {
        var out = Val.none;
        for (final m in members) {
          final result = _run(_codeOf(m, Val(a)), m.$2.isGetter ? Args() : args);
          out |= m.$2.isGetter ? _runAll(result, args, f, name) : result;
        }
        return out;
      }
      final field = _propertyOf(Val(a), name, f, quiet: true);
      if (field.holdsCode) return _runAll(field, args, f, name);
    }
    if (a is! Thing) {
      final known = _coreMethod(a, name, args, f);
      if (known != null) return known;
    }
    final ext = tree.extensionWith(name, f.path);
    if (ext != null) return _run(_codeOf((ext, ext.methods[name]!), Val(a)), args);
    _lose(Val(a), f, 'a method the walk does not know: $name()');
    return _unknown('$name()', args, f);
  }

  Val _runAll(Val code, Args args, _Frame f, String label) {
    if (!code.holdsCode) return _unknown(label, args, f);
    return code.code.fold(Val.none, (out, c) => out | _run(c, args));
  }

  /// `rpc(name, params: …)`: the answer of each function the name can be.
  Val _serverCall(MethodInvocation e, Args args, _Frame f) {
    final site = '${f.path}:${e.offset}';
    final names = args.at(0).words;
    AnswerCall call(String fn, String at) => calls.putIfAbsent('$fn@$at', () => AnswerCall(fn, at));
    var out = Val.none;
    for (final w in names) {
      named.add(site);
      out |= Val(Wire(call(w.text, w.site), ''));
    }
    if (names.isNotEmpty) return out;
    helpers.addAll(_members);
    for (final fn in declaredAt[site] ?? const <String>[]) {
      out |= Val(Wire(call(fn, site), ''));
    }
    return out;
  }

  // --- running code --------------------------------------------------------

  /// Runs [c] with [args]. A function that is already running with the same
  /// kind of values is not entered again: a reader that reads its own children
  /// ends there.
  Val _run(Code c, Args args, {bool asEntry = false}) {
    final node = c.node;
    if (node is ConstructorDeclaration) return _construct(c, node, args, asEntry: asEntry);
    final (FormalParameterList? parameters, FunctionBody body, TypeAnnotation? type) = switch (node) {
      FunctionExpression() => (node.parameters, node.body, null),
      FunctionDeclaration() => (
        node.functionExpression.parameters,
        node.functionExpression.body,
        node.returnType,
      ),
      MethodDeclaration() => (node.parameters, node.body, node.returnType),
      _ => throw StateError('not code: ${node.runtimeType}'),
    };
    final from = _Frame(c.path, c.reader, Scope());
    if (!asEntry && !_worthRunning(c, args)) return _as(Val.none, type, from);
    final member = c.scope == null ? '${c.path}#${_memberName(c)}' : c.member;
    if (!asEntry) entered.add(member);
    return _guard(c, args, () {
      final asks = c.asks || args.holdsAsking || c.self.things.any((t) => t.fields.values.any((v) => v.holdsAsking));
      final f = _Frame(c.path, c.reader, Scope(c.scope), self: c.self, owner: c.owner, member: member, asks: asks);
      _members.add(member);
      _bind(parameters, args, f);
      _body(body, f);
      _members.removeLast();
      return _as(f.returned, type, f);
    });
  }

  static String _memberName(Code c) => switch (c.node) {
    FunctionDeclaration(:final name) => name.lexeme,
    MethodDeclaration(:final name) => '${c.owner?.name}.${name.lexeme}',
    ConstructorDeclaration(:final name) => '${c.owner?.name}.${name?.lexeme ?? 'new'}',
    _ => '',
  };

  /// Code outside the files that call the server matters only with an answer,
  /// or with code that may fetch one, in hand.
  bool _worthRunning(Code c, Args args) =>
      c.scope != null ||
      args.holdsAnswer ||
      args.holdsAsking ||
      c.self.holdsAnswer ||
      c.self.things.any((t) => t.fields.values.any((v) => v.holdsAsking)) ||
      callers.contains(c.path);

  Val _guard(Code c, Args args, Val Function() run) {
    final key = '${c.key}(${args.key})${c.self.key}';
    final known = _known[key];
    if (known != null) return known;
    final shape = '${c.path}:${c.node.offset}(${args.all.map(_shape).join(';')})${_shape(c.self)}';
    if (_depth > 200 || !_running.add(shape)) return Val.none;
    _depth++;
    final result = run();
    _depth--;
    _running.remove(shape);
    return _known[key] = result;
  }

  /// The kind of [v] without its place in the answer.
  static String _shape(Val v) => v.atoms
      .map(
        (a) => switch (a) {
          Wire() => 'w',
          Words() => a.key,
          Thing() => a.type.key,
          Box() => 'b',
          Code() => '${a.path}:${a.node.offset}',
        },
      )
      .toSet()
      .join('+');

  void _bind(FormalParameterList? list, Args args, _Frame f, {Map<String, Val>? fields}) {
    var i = 0;
    for (final p in list?.parameters ?? const <FormalParameter>[]) {
      final name = p.name?.lexeme ?? '';
      var value = p.isNamed ? args.named[name] ?? Val.none : args.at(i++);
      if (!value.isKnown && p.defaultClause != null) value = _eval(p.defaultClause!.value, f);
      final type = p is FieldFormalParameter ? p.type ?? f.owner?.fieldType(name) : p.type;
      value = _as(value, type, f);
      if (p is FieldFormalParameter || p is SuperFormalParameter) fields?[name] = value;
      f.scope.declare(name, value);
    }
  }

  // --- constructors --------------------------------------------------------

  Val _creation(InstanceCreationExpression e, _Frame f) {
    final type = e.constructorName.type;
    final name = e.constructorName.name?.name ?? '';
    final args = _args(e.argumentList, f);
    final d = tree.find(type.name.lexeme, f.path);
    if (d is DeclaredType) return _create(d, name, args, f);
    // `const p.X(…)` reads as the constructor X of the type p.
    final prefix = type.importPrefix?.name.lexeme;
    final before = prefix == null ? null : tree.find(prefix, f.path);
    if (before is DeclaredType) return _onType(prefix!, type.name.lexeme, args, f);
    return _unknown(name.isEmpty ? type.name.lexeme : '${type.name.lexeme}.$name', args, f);
  }

  Val _create(DeclaredType type, String name, Args args, _Frame f) {
    final node = type.constructors[name];
    if (node == null) {
      final value = _static(type, name);
      if (value.holdsCode) return _runAll(value, args, f, '${type.name}.$name');
      _lose(Val(Box(slots: {for (final (i, v) in args.all.indexed) '$i': v})), f, 'handed to ${type.name}');
      return Val(Thing(type));
    }
    return _run(_constructor(type, node), args);
  }

  Code _constructor(DeclaredType type, ConstructorDeclaration node) =>
      Code(node, type.path, '${type.name} ${type.path}', self: Val(Thing(type)), owner: type, asks: callers.contains(type.path));

  Val _tearOff(NamedType type, String? name, _Frame f) {
    final d = tree.find(type.name.lexeme, f.path);
    return d is DeclaredType ? _tearOffOf(d, name ?? 'new') : Val.none;
  }

  Val _tearOffOf(DeclaredType type, String name) {
    final node = type.constructors[name == 'new' ? '' : name];
    return node == null ? Val.none : Val(_constructor(type, node));
  }

  Val _construct(Code c, ConstructorDeclaration node, Args args, {required bool asEntry}) {
    final type = c.owner!;
    if (!asEntry && !_worthRunning(c, args)) return Val(Thing(type));
    if (!asEntry) entered.add('${c.path}#${_memberName(c)}');
    return _guard(c, args, () {
      final fields = <String, Val>{};
      final f = _Frame(c.path, c.reader, Scope(), self: c.self, owner: type, member: '${c.path}#${_memberName(c)}');
      final result = _build(type, node, args, f, fields);
      if (result != null) return result;
      final thing = Thing(type, fields);
      if (fields.values.any((v) => v.holdsAsking)) {
        made[thing.key] = thing;
      }
      return Val(thing);
    });
  }

  /// Runs the constructor [node] into [fields]; gives a value of its own when
  /// it is a factory or hands on to another constructor.
  Val? _build(DeclaredType type, ConstructorDeclaration node, Args args, _Frame f, Map<String, Val> fields) {
    _bind(node.parameters, args, f, fields: fields);
    final to = node.redirectedConstructor;
    if (to != null) return _runAll(_tearOff(to.type, to.name?.name, f), args, f, to.type.name.lexeme);
    if (node.factoryKeyword != null) {
      _body(node.body, f);
      return f.returned;
    }
    for (final i in node.initializers) {
      switch (i) {
        case ConstructorFieldInitializer():
          fields[i.fieldName.name] = _as(_eval(i.expression, f), type.fieldType(i.fieldName.name), f);
        case RedirectingConstructorInvocation():
          return _create(type, i.constructorName?.name ?? '', _args(i.argumentList, f), f);
        case SuperConstructorInvocation():
          _buildParent(type, i.constructorName?.name ?? '', _args(i.argumentList, f), f, fields);
        default:
      }
    }
    final inBody = _Frame(f.path, f.reader, f.scope, self: Val(Thing(type, Map.of(fields))), owner: type);
    _body(node.body, inBody);
    return null;
  }

  void _buildParent(DeclaredType type, String name, Args args, _Frame f, Map<String, Val> fields) {
    for (final p in type.parents) {
      // A class may extend one of the same name from another package.
      final d = p.name.lexeme == type.name ? null : tree.find(p.name.lexeme, type.path);
      final node = d is DeclaredType ? d.constructors[name] : null;
      if (node == null) continue;
      _build(d! as DeclaredType, node, args, _Frame(d.path, '${d.name} ${d.path}', Scope(), owner: d as DeclaredType), fields);
      return;
    }
    _unknown('super', args, f);
  }
}
