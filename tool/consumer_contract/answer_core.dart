// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'answer_walk.dart';

/// What Dart's own lists, maps, texts and futures do with a value, and the
/// query builder of the client library, by the names of their members.
extension _Core on AnswerWalk {
  /// Give the list, map or future itself, or fewer of its elements.
  static const _same = {
    'toList', 'toSet', 'cast', 'whereType', 'where', 'whereNotNull', 'skip', 'take', 'skipWhile', 'takeWhile', //
    'sublist', 'getRange', 'followedBy', 'timeout', 'catchError', 'onError', 'whenComplete', 'asStream', //
    'select', 'order', 'limit', 'range', 'eq', 'neq', 'gt', 'gte', 'lt', 'lte', 'inFilter', 'filter', //
    'ilike', 'like', 'or', 'not', 'match', 'count', //
    'single', 'maybeSingle', 'withConverter', 'retry', 'sorted', 'sortedBy', 'sort', 'addAll', 'clear', //
  };

  /// Give one element.
  static const _one = {
    'elementAt', 'elementAtOrNull', 'firstWhere', 'lastWhere', 'singleWhere', 'firstWhereOrNull', //
    'lastWhereOrNull', 'singleWhereOrNull', 'reduce', 'removeAt', 'removeLast', 'removeFirst', //
  };

  /// Run code for each element and give nothing of it.
  static const _asks = {'any', 'every', 'forEach', 'removeWhere', 'retainWhere', 'indexWhere', 'updateAll'};

  /// Look at the value as one text, number or list.
  static const _plain = {
    'toString', 'contains', 'containsValue', 'join', 'indexOf', 'lastIndexOf', 'compareTo', 'startsWith', //
    'endsWith', 'trim', 'split', 'toLowerCase', 'toUpperCase', 'replaceAll', 'replaceFirst', 'substring', //
    'padLeft', 'padRight', 'toInt', 'toDouble', 'round', 'floor', 'ceil', 'abs', 'toStringAsFixed', 'clamp', //
    'difference', 'isBefore', 'isAfter', 'toUtc', 'toLocal', 'noSuchMethod', //
  };

  /// Read one name of a map.
  static const _keyed = {'containsKey', 'remove', 'putIfAbsent', 'update'};

  static const _plainProperties = {
    'length', 'isEmpty', 'isNotEmpty', 'hashCode', 'runtimeType', 'isNegative', 'keys', 'count', //
  };
  static const _oneProperties = {'first', 'last', 'single', 'firstOrNull', 'lastOrNull', 'singleOrNull'};
  static const _sameProperties = {'reversed', 'nonNulls', 'wait', 'indexed', 'stream', 'future', 'iterator', 'data', 'value'};

  /// Functions and constructors that give what they are given, or what the
  /// code they are given returns.
  static const _handsBack = {
    'Future', 'Future.value', 'Future.sync', 'Future.microtask', 'Future.wait', 'Future.delayed', //
    'Map.from', 'Map.of', 'Map.unmodifiable', 'Map.castFrom', 'List.from', 'List.of', 'List.unmodifiable', //
    'List.castFrom', 'Set.from', 'Set.of', 'Set.unmodifiable', 'LinkedHashMap.from', 'LinkedHashMap.of', //
    'UnmodifiableListView', 'UnmodifiableMapView', 'SplayTreeMap.from', 'SplayTreeMap.of', 'Iterable.castFrom', //
    'jsonDecode', 'json.decode', 'compute', 'Isolate.run', 'runZonedGuarded', 'Stream.fromFuture', 'Stream.value', //
    'Map.fromEntries', 'Stream.fromIterable', //
    // Riverpod: a provider is what the code it is made with returns.
    'Provider', 'FutureProvider', //
  };

  /// Functions that look at a value and keep nothing of it.
  static const _looksOnly = {
    'jsonEncode', 'identical', 'print', 'debugPrint', 'unawaited', 'log', 'DateTime.parse', 'DateTime.tryParse', //
    'int.parse', 'int.tryParse', 'double.parse', 'double.tryParse', 'num.parse', 'num.tryParse', 'Object.hash', //
    'Object.hashAll', 'Uri.parse', 'Uri.tryParse', 'BigInt.parse', 'BigInt.tryParse', 'FormatException', //
    'StateError', 'ArgumentError', 'ArgumentError.value', 'Exception', 'UnsupportedError', 'base64Decode', //
    'listEquals', 'mapEquals', 'setEquals', 'contains()', 'containsKey()', 'indexOf()', 'byName()', 'compareTo()', //
    'startsWith()', 'endsWith()', 'write()', 'writeln()', 'remove()', 'isAfter()', 'isBefore()', 'isAtSameMomentAs()', //
    'difference()', 'format()', 'parse()', 'tryParse()', 'hasMatch()', 'firstMatch()', 'RangeError', //
  };

  Val _element(Atom a) => _elementOf(Val(a));

  /// `value.name` of a list, map or text.
  Val _coreProperty(Atom a, String name, _Frame f) {
    if (_plainProperties.contains(name)) {
      _use(Val(a));
      return Val.none;
    }
    if (_oneProperties.contains(name)) return _element(a);
    if (_sameProperties.contains(name)) return Val(a);
    if (name == 'values') return Val(Box(rest: _under(a)));
    if (name == 'entries') return Val(Box(rest: Val(Box(slots: {'key': Val.none, 'value': _under(a)}))));
    if (a is Box) return Val.none;
    final ext = tree.extensionWith(name, f.path);
    final m = ext?.methods[name];
    if (m != null) return _run(_codeOf((ext!, m), Val(a)), Args());
    _lose(Val(a), f, 'a property the walk does not know: $name');
    return Val.none;
  }

  /// The values of a map whose names are themselves data.
  Val _under(Atom a) => switch (a) {
    Wire() => Val(a.at('*')),
    Box() => a.any,
    _ => Val.none,
  };

  /// `value.name(args)` of a list, map, text or future; null when Dart's own
  /// types have no such method.
  Val? _coreMethod(Atom a, String name, Args args, _Frame f) {
    final code = Val.of(args.all.expand((v) => v.code));
    Val each(Val Function(Code) run) => code.code.fold(Val.none, (out, c) => out | run(c));
    final whole = Val(a);

    if (name == 'then') return each((c) => _run(c, Args([whole])));
    if (name == 'fold') {
      final start = args.at(0);
      return each((c) {
        final once = _run(c, Args([start, _element(a)]));
        return start | once | _run(c, Args([start | once, _element(a)]));
      });
    }
    if (_plain.contains(name)) {
      _use(whole);
      args.all.forEach(_use);
      return Val.none;
    }
    if (_keyed.contains(name)) {
      final at = _at(whole, args.at(0), f);
      return name == 'containsKey' ? Val.none : at | each((c) => _run(c, Args([at])));
    }
    Val run(Code c) => _run(
      c,
      _positional(c) == 2 && !const {'reduce', 'sort', 'sorted'}.contains(name)
          ? Args([Val.none, _under(a)])
          : Args([_element(a), _element(a)]),
    );
    if (name == 'map') return Val(Box(rest: each(run)));
    if (name == 'expand') return Val(Box(rest: _elementOf(each(run))));
    if (_asks.contains(name)) {
      each(run);
      return Val.none;
    }
    if (_one.contains(name)) return _element(a) | each(run);
    if (_same.contains(name)) {
      each(run);
      if (name == 'followedBy' || name == 'addAll') return whole | args.at(0);
      return whole;
    }
    return a is Box ? _unknown('$name()', args, f) : null;
  }

  /// How many values the code [c] takes in order.
  static int _positional(Code c) {
    final list = switch (c.node) {
      FunctionExpression(:final parameters) => parameters,
      FunctionDeclaration(:final functionExpression) => functionExpression.parameters,
      MethodDeclaration(:final parameters) => parameters,
      ConstructorDeclaration(:final parameters) => parameters,
      _ => null,
    };
    return list?.parameters.where((p) => p.isRequiredPositional).length ?? 0;
  }

  /// A method on something the walk knows nothing about. A list or map the
  /// function builds step by step takes what is added to it.
  Val _onUnknown(MethodInvocation e, String name, Args args, _Frame f) {
    final target = e.realTarget;
    if (const {'add', 'addAll', 'insert'}.contains(name) && target is SimpleIdentifier) {
      final given = args.all.lastOrNull ?? Val.none;
      if (f.scope.assign(target.name, name == 'addAll' ? given : Val(Box(rest: given)))) return Val.none;
    }
    final label = target is SimpleIdentifier && target.name == 'json' ? 'json.$name' : '$name()';
    return _unknown(label, args, f);
  }

  /// A call of [label], which the tree does not declare. Code handed to it is
  /// run and its result given back, as a lock or a retry of a package does.
  Val _unknown(String label, Args args, _Frame f) {
    if (label == 'MapEntry') return Val(Box(slots: {'key': args.at(0), 'value': args.at(1)}));
    if (_looksOnly.contains(label)) {
      for (final v in args.all) {
        label == 'unawaited' ? _drop(v) : _use(v);
        for (final c in v.code) {
          _run(c, Args());
        }
      }
      return Val.none;
    }
    // Riverpod: whoever watches a provider has its value.
    if (label == 'watch()' || label == 'read()') return args.at(0);
    var out = Val.none;
    final handsBack = _handsBack.contains(label);
    // `compute(read, answer)` gives the code its value.
    final given = label == 'compute' ? args.at(1) : Val.none;
    for (final v in args.all) {
      for (final c in v.code) {
        out |= _run(c, Args([given]));
      }
      if (handsBack && label != 'compute') {
        out |= v.where((a) => a is! Code);
      } else if (!handsBack) {
        _lose(v, f, 'handed to $label');
      }
    }
    return out;
  }
}
