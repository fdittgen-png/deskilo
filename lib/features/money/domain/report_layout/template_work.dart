// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One run of the template engine, with its work counted.
//
// The limit sits in the engine's own tree and not in the text of a design: whatever the engine makes of a text, it is the
// tree that runs. Before the run every loop over numbers is read there. During it every tag, every pass of a loop, every
// text that is written and every value that a filter makes longer is counted, because a loop over the lines of a document
// and a value that is put together out of itself are only as long as the document makes them.
import 'dart:async';

import 'package:deskilo_document_model/layout_units.dart';
import 'package:liquify/liquify.dart' show Environment, FilterRegistry, TagRegistry;
import 'package:liquify/parser.dart'
    show
        ASTNode,
        ArrayAccess,
        Assignment,
        BinaryOperation,
        Evaluation,
        Evaluator,
        Filter,
        FilteredExpression,
        GroupedExpression,
        Identifier,
        Literal,
        LiteralType,
        MemberAccess,
        NamedArgument,
        Tag,
        TextNode,
        UnaryOperation,
        Variable,
        parseInput;

/// How often the loops over numbers of one design may run, all of them multiplied as if each stood inside the others.
const double _maxRepeats = 10000;

/// How many tags one design may run.
const int _maxTags = 50000;

/// How many texts and placeholders one design may write; each pass of a loop counts as one more.
const int _maxWrites = 1000000;

/// How many characters one design may write, those it keeps in a variable included.
const int _maxWritten = 10000000;

/// How long one value may become: its characters, or the elements of a list with all they hold.
const int _maxValue = 1000000;

/// How many characters and elements the filters of one design may make altogether.
const int _maxMade = 1000000000;

/// How long the condition may be that a filter such as where_exp reads out of a text.
const int _maxCondition = 500;

/// The refusal of a design because of [why], with the start of [text] as its place.
LayoutException templateRefusal(String why, String text) {
  final place = layoutExcerpt(text);
  return LayoutException(LayoutError.liquid, '$why: $place', place: place);
}

/// [source] filled with [data]; a [LayoutException] when it asks for more work than a document can need.
String runTemplate(String source, Map<String, Object?> data) {
  final nodes = parseInput(source);
  final work = _TemplateWork(source, data);
  final counted = work.counted(nodes);
  final evaluator = Evaluator(work.environment());
  // The engine starts some tags as a future and waits for none of them: a refusal inside one arrives nowhere but here. It
  // is told below; every other error goes where it went before.
  runZoned(
    () => evaluator.evaluateNodes(counted),
    zoneSpecification: ZoneSpecification(
      handleUncaughtError: (self, parent, zone, error, stackTrace) {
        if (!identical(error, work.refusal)) parent.handleUncaughtError(zone, error, stackTrace);
      },
    ),
  );
  if (work.refusal case final refusal?) throw refusal;
  return evaluator.buffer.toString();
}

/// Counts what one run of a design does, and refuses it at the first limit it passes.
class _TemplateWork {
  _TemplateWork(this._source, this._data);

  final String _source;
  final Map<String, Object?> _data;

  /// Why the run was refused; null while it is within its limits.
  LayoutException? refusal;

  double _repeats = 1;
  int _tags = 0;
  int _writes = 0;
  int _written = 0;
  int _made = 0;

  /// The tag or placeholder that is being read, for the place of a refusal.
  ASTNode _at = TextNode('');

  /// What the document itself brings, so that a long document is not taken for a value that a design made long.
  late final int _brought = _size(_data, 1 << 50);

  /// The filters that count, under names no design can write.
  static final Filter _count = Filter(Identifier(' count'), []);
  static final Filter _countOnly = Filter(Identifier(' count only'), []);

  /// Ends the run. It stays refused: what the engine still does after a refusal it lost ends at its next step.
  Never _refuse([String why = 'the design asks for too much work', String? place]) =>
      throw refusal ??= templateRefusal(why, place ?? _source);

  // --- before the run ---

  /// [nodes] of a body with everything counted that they write.
  List<ASTNode> counted(List<ASTNode> nodes) => [
        for (final node in nodes)
          if (node is Tag) ...[
            // the items of a cycle become a part of a name, all of them at every run
            if (node.name == 'cycle')
              for (final item in _items(node)) FilteredExpression(item, [_countOnly]),
            // raw text is written as text, so it counts like one
            if (node.name == 'raw')
              for (final text in node.content) FilteredExpression(text, [_count])
            else
              _tag(node),
          ] else if (node is Assignment)
            node
          else
            FilteredExpression(_expression(_at = node), [_count]),
      ];

  /// The values the cycle [tag] goes through.
  List<ASTNode> _items(Tag tag) => [
        for (final node in tag.content)
          if (node case NamedArgument(value: Literal(type: LiteralType.array, :final List<ASTNode> value)))
            ...value
          else
            node,
      ];

  /// [tag] with its expressions and its body counted. A loop gets one more text, so that a pass without content counts.
  Tag _tag(Tag tag) {
    _at = tag;
    final name = tag.name;
    if (name == 'repeat') {
      final times = tag.content.firstOrNull;
      if (times is! Literal || times.value is! int) _refuseLoop();
      if (times.value != 0) _repeat(times.value as int);
    }
    return Tag(
      name,
      name == 'liquid' ? counted(tag.content) : [for (final node in tag.content) _expression(node)],
      filters: [for (final filter in tag.filters) _filter(filter), if (name == 'echo') _count],
      body: [
        if (const {'for', 'tablerow', 'repeat'}.contains(name)) FilteredExpression(TextNode(''), [_count]),
        ...counted(tag.body),
      ],
    );
  }

  /// [node] with every sum in it counted, since a sum of texts is a longer text; its loops over numbers are refused here
  /// when they do not say how long they are, or are too long together.
  ASTNode _expression(ASTNode node) {
    switch (node) {
      case BinaryOperation(:final left, :final operator, :final right):
        if (operator == '..') _range(left, right);
        final operation = BinaryOperation(_expression(left), operator, _expression(right));
        return operator == '+' ? FilteredExpression(operation, [_sum]) : operation;
      case UnaryOperation(:final operator, :final expression):
        return UnaryOperation(operator, _expression(expression));
      case GroupedExpression(:final expression):
        return GroupedExpression(_expression(expression));
      case Assignment(:final variable, :final value):
        return Assignment(variable, _expression(value));
      case FilteredExpression(:final expression, :final filters):
        return FilteredExpression(_expression(expression), [for (final filter in filters) _filter(filter)]);
      case Variable(:final name, :final expression):
        return Variable(name, _expression(expression));
      case NamedArgument(:final identifier, :final value):
        return NamedArgument(identifier, _expression(value));
      case ArrayAccess(:final array, :final key):
        return ArrayAccess(_expression(array), _expression(key));
      case MemberAccess(:final object, :final members):
        return MemberAccess(object, [for (final member in members) _expression(member)]);
      case Literal(type: LiteralType.array, :final List<ASTNode> value):
        return Literal([for (final item in value) _expression(item)], LiteralType.array);
      default:
        return node;
    }
  }

  static final Filter _sum = Filter(Identifier(' sum'), []);

  /// [filter] with its arguments counted.
  Filter _filter(Filter filter) => Filter(filter.name, [for (final node in filter.arguments) _expression(node)]);

  /// Counts the loop over the numbers from [first] to [last], which have to be written as whole numbers.
  void _range(ASTNode first, ASTNode last) {
    if (first is! Literal || last is! Literal) _refuseLoop();
    final (from, to) = (first.value, last.value);
    if (from is! int || to is! int) _refuseLoop();
    // as doubles: the distance of two whole numbers may be longer than a whole number
    _repeat(to.toDouble() - from.toDouble() + 1);
  }

  /// Counts a loop that runs [times] inside all the others.
  void _repeat(num times) {
    if (times > 1) _repeats *= times;
    if (times < 0 && _at is Tag && (_at as Tag).name == 'repeat' || _repeats > _maxRepeats) _refuseLoop();
  }

  /// Refuses the loop that is being read.
  Never _refuseLoop() => _refuse('a loop runs too often', _text(_at));

  /// [node] as a design writes it.
  static String _text(ASTNode node) => switch (node) {
        Tag(:final name, :final content) => ['{% $name', ...content.map(_text), '%}'].join(' '),
        Variable(:final expression) => '{{ ${_text(expression)} }}',
        BinaryOperation(:final left, operator: '..', :final right) => '(${_text(left)}..${_text(right)})',
        BinaryOperation(:final left, :final operator, :final right) => '${_text(left)} $operator ${_text(right)}',
        GroupedExpression(:final expression) => _text(expression),
        Assignment(:final variable, :final value) => '${_text(variable)} = ${_text(value)}',
        FilteredExpression(:final expression, :final filters) =>
          [_text(expression), for (final filter in filters) filter.name.name].join(' | '),
        NamedArgument(:final identifier, :final value) => '${identifier.name}: ${_text(value)}',
        MemberAccess(:final object, :final members) => [object, ...members].map(_text).join('.'),
        ArrayAccess(:final array, :final key) => '${_text(array)}[${_text(key)}]',
        Identifier(:final name) => name,
        Literal(:final value) => '$value',
        _ => '…',
      };

  // --- during the run ---

  /// The place where the engine looks up values, tags and filters; it hands it on to every inner run.
  Environment environment() {
    final environment = Environment(_data);
    for (final name in TagRegistry.tags) {
      environment.registerLocalTag(name, (content, filters) {
        if (refusal != null || ++_tags > _maxTags) _refuse();
        return TagRegistry.createTag(name, content, filters);
      });
    }
    environment
      ..registerLocalFilter(_count.name.name, (value, _, _) => _write(value))
      ..registerLocalFilter(_countOnly.name.name, (value, _, _) {
        _write(value);
        return '';
      })
      ..registerLocalFilter(_sum.name.name, (value, _, _) => _make(value));
    for (final name in FilterRegistry.getRegisteredFilterNames()) {
      final filter = FilterRegistry.getFilter(name)!;
      if (name.endsWith('_exp')) {
        environment.registerLocalFilter(name, (value, arguments, named) {
          _checkCondition(arguments);
          return filter(value, arguments, named);
        });
      } else if (_growing.contains(name)) {
        environment.registerLocalFilter(name, (value, arguments, named) {
          _checkLength(name, value, arguments);
          return _make(filter(value, arguments, named));
        });
      }
    }
    return environment;
  }

  /// The filters whose result can be longer than what they get.
  static const Set<String> _growing = {
    'append', 'prepend', 'replace', 'replace_first', 'replace_last', 'join', 'array_to_sentence_string', 'concat', //
    'push', 'unshift', 'json', 'jsonify', 'inspect', 'escape', 'xml_escape', 'escape_once', 'newline_to_br', //
    'url_encode', 'cgi_escape', 'uri_escape', 'truncate', 'truncatewords', 'date',
  };

  /// Refuses the filter [name] before it runs when it multiplies what it gets into too long a text. The others add to it or
  /// write a character as a few, so that their result can be measured when it is there.
  void _checkLength(String name, Object? value, List<Object?> arguments) {
    final int length;
    if (name == 'join' && value is List) {
      length = '${arguments.firstOrNull ?? ' '}'.length * value.length;
    } else if (name == 'replace' && arguments.length > 1) {
      final (text, old) = ('$value', '${arguments[0]}');
      final hits = old.isEmpty ? text.length + 1 : old.allMatches(text).length;
      length = hits * '${arguments[1]}'.length;
    } else {
      return;
    }
    if (length > _maxValue) _refuse();
  }

  /// Refuses the condition in [arguments] that the engine runs by itself, where nothing is counted: with a loop, a filter
  /// or a tag in it, or one that is very long.
  void _checkCondition(List<Object?> arguments) {
    if (arguments.length < 2) return;
    final condition = '${arguments[1]}';
    if (refusal != null || condition.length > _maxCondition || _running.hasMatch(condition)) _refuse();
  }

  static final RegExp _running = RegExp(r'\.\.|\||\{[{%]|[}%]\}');

  /// Counts [value], which is written now, and gives it back.
  Object? _write(Object? value) {
    if (refusal != null || ++_writes > _maxWrites) _refuse();
    _written += _size(value, _maxWritten);
    if (_written > _maxWritten) _refuse();
    return value;
  }

  /// Counts [value], which a filter or a sum has just made, and gives it back.
  Object? _make(Object? value) {
    var size = _size(value, _maxValue);
    if (size > _maxValue) size = _size(value, _maxValue + _brought);
    _made += size;
    if (refusal != null || size > _maxValue && size > _maxValue + _brought || _made > _maxMade) _refuse();
    return value;
  }

  /// How long [value] is with all it holds. It stops soon after [enough], for a list may hold the same list many times.
  static int _size(Object? value, int enough) {
    if (value is String) return value.length;
    final parts = switch (value) {
      Map() => value.values,
      Iterable() => value,
      _ => const <Object?>[],
    };
    var size = 1;
    for (final part in parts) {
      if (size > enough) break;
      size += 1 + _size(part, enough - size);
    }
    return size;
  }
}
