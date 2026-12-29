// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'answer_walk.dart';

/// The statements, patterns and collection elements of the walk.
extension _Statements on AnswerWalk {
  void _body(FunctionBody body, _Frame f) {
    switch (body) {
      case BlockFunctionBody():
        _block(body.block.statements, f);
      case ExpressionFunctionBody():
        f.returned |= _eval(body.expression, f);
      default:
    }
  }

  void _block(Iterable<Statement> statements, _Frame f) {
    // A function may be called above the line that declares it.
    for (final s in statements.whereType<FunctionDeclarationStatement>()) {
      final d = s.functionDeclaration;
      f.scope.declare(
        d.name.lexeme,
        Val(Code(d.functionExpression, f.path, f.reader, scope: f.scope, self: f.self, owner: f.owner, member: f.member, asks: f.asks)),
      );
    }
    for (final s in statements) {
      _statement(s, f);
    }
  }

  void _statement(Statement? s, _Frame f) {
    switch (s) {
      case Block():
        _block(s.statements, f.inner());
      case ExpressionStatement():
        _drop(_eval(s.expression, f));
      case VariableDeclarationStatement():
        _variables(s.variables, f);
      case PatternVariableDeclarationStatement():
        _match(s.declaration.pattern, _eval(s.declaration.expression, f), f);
      case ReturnStatement():
        f.returned |= _eval(s.expression, f);
      case YieldStatement():
        final v = _eval(s.expression, f);
        f.returned |= s.star == null ? Val(Box(rest: v)) : v;
      case IfStatement():
        final inner = f.inner();
        _condition(s.expression, s.caseClause, inner);
        final other = f.inner();
        _promote(s.expression, inner, holds: true);
        _promote(s.expression, other, holds: false);
        _statement(s.thenStatement, inner);
        _statement(s.elseStatement, other);
        if (s.elseStatement == null && _leaves(s.thenStatement)) _promote(s.expression, f, holds: false);
      case ForStatement():
        final inner = f.inner();
        _loop(s.forLoopParts, inner);
        _statement(s.body, inner);
      case WhileStatement():
        _use(_eval(s.condition, f));
        _statement(s.body, f.inner());
      case DoStatement():
        _statement(s.body, f.inner());
        _use(_eval(s.condition, f));
      case TryStatement():
        _statement(s.body, f);
        for (final c in s.catchClauses) {
          _statement(c.body, f);
        }
        _statement(s.finallyBlock, f);
      case SwitchStatement():
        final value = _eval(s.expression, f);
        for (final m in s.members) {
          final inner = f.inner();
          if (m is SwitchPatternCase) {
            _guarded(m.guardedPattern, value, inner);
          } else {
            _use(value);
          }
          _block(m.statements, inner);
        }
      case LabeledStatement():
        _statement(s.statement, f);
      default:
    }
  }

  void _variables(VariableDeclarationList list, _Frame f) {
    for (final v in list.variables) {
      f.scope.declare(v.name.lexeme, _as(_eval(v.initializer, f), list.type, f));
    }
  }

  void _condition(Expression e, CaseClause? clause, _Frame f) {
    final value = _eval(e, f);
    if (clause == null) {
      _use(value);
    } else {
      _guarded(clause.guardedPattern, value, f);
    }
  }

  /// Where [test] holds (or does not), a variable it asks for being a text or
  /// a number is one: there is no name left to read in it.
  void _promote(Expression test, _Frame f, {required bool holds}) {
    switch (test) {
      case ParenthesizedExpression():
        _promote(test.expression, f, holds: holds);
      case PrefixExpression() when test.operator.type == TokenType.BANG:
        _promote(test.operand, f, holds: !holds);
      case BinaryExpression()
          when test.operator.type == (holds ? TokenType.AMPERSAND_AMPERSAND : TokenType.BAR_BAR):
        _promote(test.leftOperand, f, holds: holds);
        _promote(test.rightOperand, f, holds: holds);
      case IsExpression(expression: final SimpleIdentifier v)
          when (test.notOperator == null) == holds && AnswerWalk._isPlain(test.type) && f.scope.knows(v.name):
        f.scope.declare(v.name, Val.none);
      default:
    }
  }

  /// Whether [s] ends the function or the turn of the loop.
  static bool _leaves(Statement s) => switch (s) {
    ReturnStatement() || ContinueStatement() || BreakStatement() => true,
    ExpressionStatement(:final expression) => expression is ThrowExpression || expression is RethrowExpression,
    Block(:final statements) => statements.isNotEmpty && _leaves(statements.last),
    _ => false,
  };

  void _guarded(GuardedPattern g, Val value, _Frame f) {
    _match(g.pattern, value, f);
    _use(_eval(g.whenClause?.expression, f));
  }

  void _loop(ForLoopParts parts, _Frame f) {
    switch (parts) {
      case ForEachPartsWithDeclaration():
        final v = parts.loopVariable;
        f.scope.declare(v.name.lexeme, _as(_elementOf(_eval(parts.iterable, f)), v.type, f));
      case ForEachPartsWithIdentifier():
        f.scope.assign(parts.identifier.name, _elementOf(_eval(parts.iterable, f)));
      case ForEachPartsWithPattern():
        _match(parts.pattern, _elementOf(_eval(parts.iterable, f)), f);
      case ForPartsWithDeclarations():
        _variables(parts.variables, f);
        _use(_eval(parts.condition, f));
      case ForPartsWithExpression():
        _eval(parts.initialization, f);
        _use(_eval(parts.condition, f));
      default:
    }
  }

  Val _switch(SwitchExpression e, _Frame f) {
    final value = _eval(e.expression, f);
    var out = Val.none;
    for (final c in e.cases) {
      final inner = f.inner();
      _guarded(c.guardedPattern, value, inner);
      out |= _eval(c.expression, inner);
    }
    return out;
  }

  /// Takes [value] apart by [pattern]: a map pattern reads the names it spells.
  void _match(DartPattern pattern, Val value, _Frame f) {
    switch (pattern) {
      case DeclaredVariablePattern():
        f.scope.declare(pattern.name.lexeme, _as(value, pattern.type, f));
      case AssignedVariablePattern():
        f.scope.assign(pattern.name.lexeme, value);
      case WildcardPattern():
        if (pattern.type != null) _use(value);
      case ParenthesizedPattern():
        _match(pattern.pattern, value, f);
      case CastPattern():
        _match(pattern.pattern, _as(value, pattern.type, f), f);
      case NullCheckPattern():
        _match(pattern.pattern, value, f);
      case NullAssertPattern():
        _match(pattern.pattern, value, f);
      case LogicalAndPattern():
        _match(pattern.leftOperand, value, f);
        _match(pattern.rightOperand, value, f);
      case LogicalOrPattern():
        _match(pattern.leftOperand, value, f);
        _match(pattern.rightOperand, value, f);
      case MapPattern():
        for (final entry in pattern.elements.whereType<MapPatternEntry>()) {
          _match(entry.value, _at(value, _eval(entry.key, f), f), f);
        }
      case ListPattern():
        for (final el in pattern.elements) {
          if (el is DartPattern) _match(el, _elementOf(value), f);
          if (el is RestPatternElement && el.pattern != null) _match(el.pattern!, value, f);
        }
      case RecordPattern():
        var i = 0;
        for (final field in pattern.fields) {
          final name = field.effectiveName ?? '\$${++i}';
          _match(field.pattern, _slot(value, name), f);
        }
      case ObjectPattern():
        _use(value);
        for (final field in pattern.fields) {
          _match(field.pattern, _propertyOf(value, field.effectiveName ?? '', f), f);
        }
      default:
        _use(value);
    }
  }

  /// The value a record or map of the app holds under [name].
  Val _slot(Val value, String name) => value.boxes.fold(
    Val.none,
    (out, b) => out | (b.slots[name] ?? b.rest),
  );

  /// The elements of a literal that stand under a known name or position.
  Map<String, Val> _slots(Iterable<CollectionElement> elements, _Frame f) {
    final out = <String, Val>{};
    for (final (i, el) in elements.indexed) {
      if (el is MapLiteralEntry) {
        final value = _eval(el.value, f);
        for (final k in _eval(el.key, f).words) {
          out[k.text] = (out[k.text] ?? Val.none) | value;
        }
      } else if (el is Expression) {
        out['$i'] = _eval(el, f);
      }
    }
    return out;
  }

  /// What else a literal can hold: spreads, loops, conditions, unknown keys.
  Val _rest(Iterable<CollectionElement> elements, _Frame f) {
    var out = Val.none;
    for (final el in elements) {
      switch (el) {
        case MapLiteralEntry():
          if (_eval(el.key, f).words.isEmpty) out |= _eval(el.value, f);
        case Expression():
        default:
          out |= _element(el, f);
      }
    }
    return out;
  }

  Val _element(CollectionElement? el, _Frame f) {
    switch (el) {
      case Expression():
        return _eval(el, f);
      case MapLiteralEntry():
        _use(_eval(el.key, f));
        return _eval(el.value, f);
      case NullAwareElement():
        return _eval(el.value, f);
      case SpreadElement():
        final v = _eval(el.expression, f);
        return _elementOf(v);
      case IfElement():
        final inner = f.inner();
        _condition(el.expression, el.caseClause, inner);
        _promote(el.expression, inner, holds: true);
        return _element(el.thenElement, inner) | _element(el.elseElement, f.inner());
      case ForElement():
        final inner = f.inner();
        _loop(el.forLoopParts, inner);
        return _element(el.body, inner);
      default:
        return Val.none;
    }
  }
}
