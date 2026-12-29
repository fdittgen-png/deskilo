// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Follows the answer of a server function through the source to the names it
// is read by. The walk runs the code of the data layer without running it: a
// variable is the set of things it can be, a condition goes both ways, a
// function that is handed an answer is entered, in whatever file it stands.
// It knows Dart's own lists, maps and futures (answer_core.dart) and nothing
// of the app: every name it finds is spelled in the source it reads.
//
// What it cannot follow it says: [AnswerCall.lost]. A value under a name that
// goes on as a whole to where the walk does not follow is written with a
// closing `.*`: its own name is known, the names within are not.
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

import 'answer_values.dart';
import 'source_tree.dart';

part 'answer_calls.dart';
part 'answer_core.dart';
part 'answer_statements.dart';

/// Where the walk stands: the function being run and what it has returned.
class _Frame {
  _Frame(this.path, this.reader, this.scope, {this.self = Val.none, this.owner, this.member = '', this.asks = false});

  final String path;

  /// The class or function, with its file, whose code this is.
  final String reader;
  final Scope scope;

  /// `this`, and the class whose member is run.
  final Val self;
  final DeclaredType? owner;

  /// The member that is run, as `path#Class.member`.
  final String member;

  /// The code may ask the server: so may a closure made here.
  final bool asks;
  Val returned = Val.none;

  /// The same function with the variables of an inner block.
  _Frame inner([Scope? within]) => _Inner(this, within ?? Scope(scope));
}

/// A block of a function: what it returns, the function returns.
class _Inner extends _Frame {
  _Inner(this.outer, Scope scope)
    : super(outer.path, outer.reader, scope, self: outer.self, owner: outer.owner, member: outer.member, asks: outer.asks);
  final _Frame outer;

  @override
  set returned(Val v) => outer.returned = v;
  @override
  Val get returned => outer.returned;
}

/// The walk over one tree. [calls] is what it found.
class AnswerWalk {
  AnswerWalk(this.tree, {required this.declaredAt, required this.callers});

  final SourceTree tree;

  /// The functions a comment beside the call at `path:offset` names.
  final Map<String, List<String>> declaredAt;

  /// The files that call the server: their code is always entered, other code
  /// only with an answer or a piece of code in hand.
  final Set<String> callers;

  /// Every call that was met, by function and place.
  final Map<String, AnswerCall> calls = {};

  /// The members that hand an answer on as it came, with the calls whose
  /// answer that is: whoever calls the member reads it.
  final Map<String, Set<Wire>> handedOn = {};

  /// The members that were entered from another member.
  final Set<String> entered = {};

  /// `path:offset` of each `rpc(…)` whose function the walk saw by name.
  final Set<String> named = {};

  /// The members and variables through which another file can call the server:
  /// their `rpc(…)` gets its function from whoever calls them, or they hold
  /// the call itself.
  final Set<String> helpers = {};

  /// The objects that were made with code of a [callers] file in a field, by
  /// their key: their members call the server through it.
  final Map<String, Thing> made = {};

  final Map<String, Val> _known = {};
  final Set<String> _running = {};
  final Map<String, Val> _fields = {};
  final Set<String> _fieldsRunning = {};
  final List<String> _members = [];
  int _depth = 0;

  /// Runs every function and member of the file at [path] once, as if
  /// something called it; with [naming] only those whose text has a match.
  void enter(String path, {RegExp? naming}) {
    final text = naming == null ? '' : tree.text(path);
    bool wanted(AstNode n) => naming == null || naming.hasMatch(text.substring(n.offset, n.end));
    for (final d in tree.declarations(path).values) {
      if (!wanted(d.node)) continue;
      if (d.node case final FunctionDeclaration f) {
        _enterMember(path, null, f, f.name.lexeme);
      }
      if (d.node case final VariableDeclaration v) _variable(d.key, v, path, null);
      if (d is! DeclaredType) continue;
      for (final m in d.methods.values.where(wanted)) {
        _enterMember(path, d, m, '${d.name}.${m.name.lexeme}');
      }
      for (final c in d.constructors.values.where(wanted)) {
        _enterMember(path, d, c, '${d.name}.${c.name?.lexeme ?? 'new'}');
      }
    }
  }

  /// Runs the members of [thing] as [enter] does, with the fields it was made
  /// with.
  void enterThing(Thing thing) {
    for (final m in thing.type.methods.values.where((m) => !m.isStatic)) {
      _enterMember(thing.type.path, thing.type, m, '${thing.type.name}.${m.name.lexeme}', as: thing);
    }
  }

  void _enterMember(String path, DeclaredType? type, AstNode node, String name, {Thing? as}) {
    final self = type == null ? Val.none : Val(as ?? Thing(type));
    final code = Code(node, path, type == null ? '$name $path' : '${type.name} $path', self: self, owner: type, asks: callers.contains(path));
    final result = _run(code, Args(), asEntry: true);
    for (final w in _answersIn(result)) {
      if (w.isWhole) {
        handedOn.putIfAbsent('$path#$name', () => {}).add(w);
      } else {
        w.call.reads(code.reader, '${w.path}.*');
      }
    }
  }

  /// Every value of an answer within [value].
  Iterable<Wire> _answersIn(Val value) sync* {
    for (final a in value.atoms) {
      if (!a.holdsAnswer) continue;
      switch (a) {
        case Wire():
          yield a;
        case Box():
          yield* _answersIn(a.any);
        case Thing():
          for (final f in a.fields.values) {
            yield* _answersIn(f);
          }
        default:
      }
    }
  }

  /// [value] is used as a plain value: compared, printed, or read as a number.
  void _use(Val value) {
    for (final w in value.wires) {
      if (w.isWhole) w.call.asOneValue = true;
    }
  }

  /// Nothing takes [value]: a statement of its own, or handed on as nothing.
  void _drop(Val value) {
    for (final w in _answersIn(value)) {
      if (w.isWhole) w.call.dropped = true;
    }
  }

  /// [value] goes where the walk does not follow, for the reason [why].
  void _lose(Val value, _Frame f, String why) {
    for (final w in _answersIn(value)) {
      if (w.isWhole) {
        w.call.lost.add(why);
      } else {
        w.call.reads(f.reader, '${w.path}.*');
      }
    }
  }

  /// The value under the name [key] (or at a position) of [value].
  Val _at(Val value, Val key, _Frame f, {int? position}) {
    var out = Val.none;
    for (final a in value.atoms) {
      switch (a) {
        case Wire() when position != null:
          out |= Val(a.element);
        case Wire() when key.words.isEmpty:
          // A key that is itself data: `prices[unit]`.
          _use(key);
          out |= Val(a.at('*'));
        case Wire():
          for (final k in key.words) {
            final at = a.at(k.text);
            a.call.reads(k.reader, at.path);
            out |= Val(at);
          }
        case Box():
          if (key.words.isEmpty) {
            out |= a.slots['$position'] ?? (position == null ? a.any : a.rest);
          } else {
            for (final k in key.words) {
              out |= a.slots[k.text] ?? a.rest;
            }
          }
        case Thing():
          for (final m in _membersOf(a.type, '[]')) {
            out |= _run(_codeOf(m, Val(a)), Args([key]));
          }
        default:
      }
    }
    return out;
  }

  /// One element of the list [value].
  Val _elementOf(Val value) {
    var out = Val.none;
    for (final a in value.atoms) {
      if (a is Wire) out |= Val(a.element);
      if (a is Box) out |= a.any;
    }
    return out;
  }

  /// What [e] can be; reads and losses on the way are noted.
  Val _eval(Expression? e, _Frame f) {
    switch (e) {
      case null:
        return Val.none;
      case SimpleStringLiteral():
        return Val(Words(e.value, '${f.path}:${e.offset}', f.reader));
      case AdjacentStrings():
        return e.stringValue == null
            ? _text(e.strings, e, f)
            : Val(Words(e.stringValue!, '${f.path}:${e.offset}', f.reader));
      case StringInterpolation():
        return _text([e], e, f);
      case ParenthesizedExpression():
        return _eval(e.expression, f);
      case AwaitExpression():
        return _eval(e.expression, f);
      case PostfixExpression():
        return _eval(e.operand, f);
      case PrefixExpression():
        _use(_eval(e.operand, f));
        return Val.none;
      case AsExpression():
        return _as(_eval(e.expression, f), e.type, f);
      case IsExpression():
        _use(_eval(e.expression, f));
        return Val.none;
      case ConditionalExpression():
        final inner = f.inner();
        _use(_eval(e.condition, inner));
        final other = f.inner();
        _promote(e.condition, inner, holds: true);
        _promote(e.condition, other, holds: false);
        return _eval(e.thenExpression, inner) | _eval(e.elseExpression, other);
      case BinaryExpression():
        return _binary(e, f);
      case AssignmentExpression():
        return _assign(e, f);
      case SimpleIdentifier():
        return _name(e.name, f, e.offset);
      case PrefixedIdentifier():
        return _property(e.prefix, e.identifier.name, f, e.offset);
      case PropertyAccess():
        return _property(e.realTarget, e.propertyName.name, f, e.offset);
      case IndexExpression():
        final target = _eval(e.realTarget, f);
        final index = e.index;
        final key = _eval(index, f);
        return _at(target, key, f, position: index is IntegerLiteral ? index.value : null);
      case MethodInvocation():
        return _invocation(e, f);
      case InstanceCreationExpression():
        return _creation(e, f);
      case FunctionExpressionInvocation():
        final code = _eval(e.function, f);
        return _runAll(code, _args(e.argumentList, f), f, 'a function value');
      case FunctionExpression():
        return Val(Code(e, f.path, f.reader, scope: f.scope, self: f.self, owner: f.owner, member: f.member, asks: f.asks));
      case FunctionReference():
        return _eval(e.function, f);
      case ConstructorReference():
        return _tearOff(e.constructorName.type, e.constructorName.name?.name, f);
      case CascadeExpression():
        final target = _eval(e.target, f);
        final inner = f.inner()..scope.declare('..', target);
        for (final s in e.cascadeSections) {
          _eval(s, inner);
        }
        return target;
      case ListLiteral():
        return Val(Box(slots: _slots(e.elements, f), rest: _rest(e.elements, f)));
      case SetOrMapLiteral():
        return Val(Box(slots: _slots(e.elements, f), rest: _rest(e.elements, f)));
      case RecordLiteral():
        var i = 0;
        return Val(
          Box(
            slots: {
              for (final field in e.fields)
                field is RecordLiteralNamedField ? field.name.lexeme : '\$${++i}':
                    _eval(field.fieldExpression, f),
            },
          ),
        );
      case SwitchExpression():
        return _switch(e, f);
      case ThrowExpression():
        _use(_eval(e.expression, f));
        return Val.none;
      case ThisExpression():
        return f.self;
      default:
        return Val.none;
    }
  }

  /// A text put together from [parts]: known when every part is.
  Val _text(Iterable<StringLiteral> parts, Expression whole, _Frame f) {
    var texts = <String>[''];
    void add(Iterable<String> next) {
      texts = [
        for (final a in texts)
          for (final b in next) '$a$b',
      ];
      if (texts.length > 40) texts = [];
    }

    void read(StringLiteral s) {
      switch (s) {
        case SimpleStringLiteral():
          add([s.value]);
        case AdjacentStrings():
          s.strings.forEach(read);
        case StringInterpolation():
          for (final el in s.elements) {
            if (el is InterpolationString) add([el.value]);
            if (el is InterpolationExpression) {
              final v = _eval(el.expression, f);
              _use(v);
              add(v.words.map((w) => w.text));
            }
          }
      }
    }

    parts.forEach(read);
    return texts.fold(
      Val.none,
      (v, t) => v | Val(Words(t, '${f.path}:${whole.offset}', f.reader)),
    );
  }

  Val _binary(BinaryExpression e, _Frame f) {
    final left = _eval(e.leftOperand, f);
    final right = _eval(e.rightOperand, f);
    switch (e.operator.type) {
      case TokenType.QUESTION_QUESTION:
        return left | right;
      case TokenType.PLUS:
        // Two lists of the app put together; an answer itself is never added.
        _use(left);
        _use(right);
        return left.where((a) => a is Box) | right.where((a) => a is Box);
      default:
        _use(left);
        _use(right);
        return Val.none;
    }
  }

  Val _assign(AssignmentExpression e, _Frame f) {
    final value = _eval(e.rightHandSide, f);
    switch (e.leftHandSide) {
      case final SimpleIdentifier i:
        if (!f.scope.assign(i.name, value)) _store(i.name, value, f);
      case final PropertyAccess p when p.realTarget is ThisExpression:
        _store(p.propertyName.name, value, f);
      case final IndexExpression x:
        final target = x.realTarget;
        _use(_eval(x.index, f));
        if (target is SimpleIdentifier && f.scope.knows(target.name)) {
          final key = _eval(x.index, f).words;
          f.scope.assign(
            target.name,
            Val(
              key.isEmpty
                  ? Box(rest: value)
                  : Box(slots: {for (final k in key) k.text: value}),
            ),
          );
        } else {
          _lose(value, f, 'kept in a list or map outside the function');
        }
      default:
        _lose(value, f, 'kept in another object');
    }
    return value;
  }

  /// The field [name] of the object whose code runs is given [value].
  void _store(String name, Val value, _Frame f) {
    if (!value.isKnown) return;
    final type = f.owner;
    if (type == null) return _lose(value, f, 'kept in a variable of the file');
    final declared = _fieldOf(type, name);
    if (declared == null) return _lose(value, f, 'kept in a field that is not seen');
    final kept = _as(value, declared.$1.fieldType(name), f);
    if (kept.holdsAnswer) _lose(kept, f, 'kept in a field of the object');
    final key = '${declared.$1.key}.$name';
    _fields[key] = (_fields[key] ?? Val.none) | kept;
  }

  /// [value] where a [type] is declared: as a text, a number or a date it is
  /// read to its end.
  Val _as(Val value, TypeAnnotation? type, _Frame f) {
    final inner = _awaited(type);
    if (_isPlain(inner)) {
      // Handed on as nothing, an answer is thrown away.
      const {'void', 'Null'}.contains((inner as NamedType?)?.name.lexeme) ? _drop(value) : _use(value);
      return value.where((a) => a is! Wire);
    }
    return value.isKnown ? value : _ofType(inner, f.path);
  }

  /// An object of the class [type] names, of which nothing else is known.
  Val _ofType(TypeAnnotation? type, String path) {
    final t = _awaited(type);
    if (t is! NamedType) return Val.none;
    final d = tree.find(t.name.lexeme, path);
    return d is DeclaredType ? Val(Thing(d)) : Val.none;
  }

  /// [type] without the future around it.
  static TypeAnnotation? _awaited(TypeAnnotation? type) =>
      type is NamedType && const {'Future', 'FutureOr'}.contains(type.name.lexeme)
      ? type.typeArguments?.arguments.firstOrNull
      : type;

  /// Whether a [type] holds no names to read: a text, a number, a date, or a
  /// list or map of these.
  static bool _isPlain(TypeAnnotation? type) =>
      type is NamedType &&
      (const {
            'String', 'int', 'double', 'num', 'bool', 'DateTime', 'Duration', 'void', 'Never', 'Null', 'BigInt', //
          }.contains(type.name.lexeme) ||
          const {'List', 'Set', 'Iterable', 'Map'}.contains(type.name.lexeme) &&
              type.typeArguments != null &&
              type.typeArguments!.arguments.every(_isPlain));
}
