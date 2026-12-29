// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the walk through the source (answer_walk.dart) knows about a value:
// only what matters for finding the names an answer is read by. A number or a
// date is nothing here; a value of the answer, a text that may become a key, a
// piece of code that may be run, and an object or list that holds one of these
// are something.
import 'package:analyzer/dart/ast/ast.dart';

import 'source_tree.dart';

/// One call of a server function in the source, and what became of its answer.
class AnswerCall {
  AnswerCall(this.function, this.site);

  /// The server function.
  final String function;

  /// `path:offset` of the name in the source.
  final String site;

  /// The paths read, by the reader (class and file) that spells them.
  final Map<String, Set<String>> paths = {};

  /// The answer itself was used as one value: a text, a number, "is it null".
  bool asOneValue = false;

  /// Somewhere the answer is let go without a look.
  bool dropped = false;

  /// Why the answer could not be followed to its end; empty when it could.
  final Set<String> lost = {};

  /// Notes that [reader] reads [path].
  void reads(String reader, String path) =>
      paths.putIfAbsent(reader, () => {}).add(path);

  /// Nothing in the source looks at the answer.
  bool get thrownAway => dropped && lost.isEmpty && paths.isEmpty && !asOneValue;

  /// The walk met the call and saw nobody take or drop its answer.
  bool get vanished => !dropped && lost.isEmpty && paths.isEmpty && !asOneValue;
}

/// One thing a value can be. Two atoms with the same [key] are the same.
sealed class Atom {
  String get key;

  /// Whether a value of an answer is this atom or lies within it.
  bool get holdsAnswer;
}

/// The value at [path] of the answer of [call]; the whole answer has the empty
/// path. `sends[].id` is the `id` of each element of `sends`.
class Wire extends Atom {
  Wire(this.call, this.path);
  final AnswerCall call;
  final String path;

  /// The answer itself or a row of it, not a value under a name.
  bool get isWhole => path.replaceAll('[]', '').isEmpty;

  Wire at(String name) => Wire(call, path.isEmpty ? name : '$path.$name');
  Wire get element => Wire(call, '$path[]');

  @override
  String get key => 'w:${call.function}@${call.site}/$path';
  @override
  bool get holdsAnswer => true;
}

/// A text the source spells: the name of a function or of a value.
class Words extends Atom {
  Words(this.text, this.site, this.reader);
  final String text;

  /// `path:offset` of where it is spelled.
  final String site;

  /// The class and file that spells it: the reader of the value it names.
  final String reader;

  @override
  String get key => 't:$text@$site';
  @override
  bool get holdsAnswer => false;
}

/// An object of a class of the tree, with the fields the walk knows.
class Thing extends Atom {
  Thing(this.type, [this.fields = const {}]);
  final DeclaredType type;
  final Map<String, Val> fields;

  @override
  late final String key =
      'o:${type.key}{${[for (final f in fields.entries) if (f.value.isKnown) '${f.key}=${f.value.key}'].join(',')}}';
  @override
  late final bool holdsAnswer = fields.values.any((v) => v.holdsAnswer);
}

/// A list, map or record the app itself builds.
class Box extends Atom {
  Box({this.slots = const {}, this.rest = Val.none});

  /// The values under a known name or position.
  final Map<String, Val> slots;

  /// Every other element.
  final Val rest;

  /// Whatever one element can be.
  Val get any => slots.values.fold(rest, (a, b) => a | b);

  @override
  late final String key =
      'b:{${[for (final s in slots.entries) '${s.key}=${s.value.key}'].join(',')}|${rest.key}}';
  @override
  late final bool holdsAnswer = any.holdsAnswer;
}

/// Something that can be called: a closure with the variables around it, or a
/// declared function, method or constructor with the object it belongs to.
class Code extends Atom {
  Code(this.node, this.path, this.reader, {this.scope, this.self = Val.none, this.owner, this.member = '', this.asks = false});
  final AstNode node;
  final String path;
  final String reader;
  final Scope? scope;
  final Val self;
  final DeclaredType? owner;

  /// It stands in a file that calls the server, or was given code that does.
  final bool asks;

  /// For a closure the member it stands in, as `path#Class.member`.
  final String member;

  @override
  late final String key =
      'c:$path:${node.offset}#${scope == null ? self.key : identityHashCode(scope)}';

  /// Code is not itself an answer; what it returns is seen when it is run.
  @override
  bool get holdsAnswer => false;
}

/// All the things a value can be: one per way through the code.
class Val {
  const Val._(this._atoms);
  factory Val(Atom atom) => Val._({atom.key: atom});

  /// Every one of [atoms].
  factory Val.of(Iterable<Atom> atoms) => Val._({for (final a in atoms) a.key: a});

  /// A value the walk knows nothing about, and need not.
  static const none = Val._({});

  final Map<String, Atom> _atoms;

  Iterable<Atom> get atoms => _atoms.values;
  bool get isKnown => _atoms.isNotEmpty;
  bool get holdsAnswer => _atoms.values.any((a) => a.holdsAnswer);
  bool get holdsCode => _atoms.values.any((a) => a is Code);

  /// Whether this is code that may ask the server.
  bool get holdsAsking => _atoms.values.any((a) => a is Code && a.asks);
  String get key => (_atoms.keys.toList()..sort()).join('+');

  Iterable<Wire> get wires => atoms.whereType();
  Iterable<Words> get words => atoms.whereType();
  Iterable<Thing> get things => atoms.whereType();
  Iterable<Box> get boxes => atoms.whereType();
  Iterable<Code> get code => atoms.whereType();

  /// This value or [other].
  Val operator |(Val other) => !other.isKnown
      ? this
      : !isKnown
      ? other
      : Val._({..._atoms, ...other._atoms});

  /// The atoms [test] keeps.
  Val where(bool Function(Atom) test) => Val._({
    for (final e in _atoms.entries)
      if (test(e.value)) e.key: e.value,
  });
}

/// The variables of a block, and of the blocks around it.
class Scope {
  Scope([this.outer]);
  final Scope? outer;
  final Map<String, Val> _vars = {};

  bool knows(String name) =>
      _vars.containsKey(name) || (outer?.knows(name) ?? false);

  Val operator [](String name) => _vars[name] ?? outer?[name] ?? Val.none;

  void declare(String name, Val value) => _vars[name] = value;

  /// An assignment adds to what the variable can be: which way the code took
  /// is not known. False when no variable has that name.
  bool assign(String name, Val value) {
    if (_vars.containsKey(name)) {
      _vars[name] = _vars[name]! | value;
      return true;
    }
    return outer?.assign(name, value) ?? false;
  }
}

/// The values a call is given.
class Args {
  Args([this.positional = const [], this.named = const {}]);
  final List<Val> positional;
  final Map<String, Val> named;

  Iterable<Val> get all => [...positional, ...named.values];
  Val at(int i) => i < positional.length ? positional[i] : Val.none;
  bool get holdsAnswer => all.any((v) => v.holdsAnswer);
  bool get holdsAsking => all.any((v) => v.holdsAsking);
  String get key =>
      '${positional.map((v) => v.key).join(';')}|${[for (final n in named.entries) '${n.key}=${n.value.key}'].join(';')}';
}
