// PROTOTYPE (evidence, not for master): a design as a tree. Loops and conditions
// are properties of elements, so any element can be moved, and reading then
// writing a design loses nothing.
import 'package:xml/xml.dart';

/// A part of a design. [attributes] are as written, `{{ }}` included; a loop is `repeat`, a condition is `if`.
class DesignNode {
  DesignNode(this.type, {Map<String, String>? attributes, this.text, List<DesignNode>? children})
      : attributes = attributes ?? {}, children = children ?? [];
  final String type;
  final Map<String, String> attributes;
  final String? text;
  final List<DesignNode> children;
}

const textTypes = {'text', 'cell', 'markup', 'liquid'};
const root = 'report-layout';

class DesignProblem implements Exception {
  DesignProblem(this.path, this.what);
  final String path, what;
  @override
  String toString() => '$path: $what';
}

// `{% raw %}` and `{% comment %}` are one piece; then a tag; then an output.
final _liquid = RegExp(r'\{%-?\s*(raw|comment)\s*-?%\}.*?\{%-?\s*end\1\s*-?%\}|\{%.*?%\}|\{\{.*?\}\}', dotAll: true);
final _hidden = RegExp('\uE000(\\d+)\uE001');
final _tag = RegExp(r'^\{%-?\s*(\w+)\s*(.*?)\s*-?%\}$', dotAll: true);

/// Reads version 1 (Liquid tags between the elements) and version 2 (properties).
DesignNode readDesign(String source) {
  final split = RegExp(r'<report-layout\b[^>]*\bversion="2"').hasMatch(source) ? null : _aroundHalf(source);
  if (split != null) {
    // A condition that stands around half an element: the design is read once with it and once without, and where the
    // two differ a <choose> holds both.
    return _either(split.$1, readDesign(split.$2), readDesign(split.$3));
  }
  return _read(source);
}

/// The first condition of [source] that encloses a start tag without its end (or an end without its start), with the
/// source as it reads when the condition holds and when it does not. Every block with the same condition goes together.
(String, String, String)? _aroundHalf(String source) {
  final open = <(String, int, int)>[]; // condition, start of the tag, end of the tag
  final blocks = <(String, int, int, int, int)>[];
  for (final m in _liquid.allMatches(source)) {
    final tag = _tag.firstMatch(m.group(0)!);
    if (tag?.group(1) == 'if') open.add((tag!.group(2)!, m.start, m.end));
    if (tag?.group(1) == 'endif' && open.isNotEmpty) { final o = open.removeLast(); blocks.add((o.$1, o.$2, o.$3, m.start, m.end)); }
  }
  bool whole(String part) {
    var depth = 0;
    for (final t in RegExp(r'<(/?)[a-z][^<>]*?(/?)>').allMatches(part.replaceAll(_liquid, ''))) {
      if (t.group(1) == '/') { if (--depth < 0) return false; } else if (t.group(2) != '/') { depth++; }
    }
    return depth == 0;
  }
  final torn = [for (final b in blocks) if (!whole(source.substring(b.$3, b.$4))) b];
  if (torn.isEmpty) return null;
  final test = torn.first.$1;
  final same = [for (final b in torn) if (b.$1 == test) b]..sort((a, b) => b.$2.compareTo(a.$2));
  var held = source, not = source;
  for (final b in same) {
    held = held.replaceRange(b.$2, b.$5, source.substring(b.$3, b.$4));
    not = not.replaceRange(b.$2, b.$5, '');
  }
  return (test, held, not);
}

DesignNode _either(String test, DesignNode a, DesignNode b) {
  if (shape(a) == shape(b)) return a;
  final x = a.children, y = b.children;
  if (a.type != b.type || '${a.attributes}${a.text}' != '${b.attributes}${b.text}' || x.isEmpty || y.isEmpty) {
    return DesignNode('choose', children: [DesignNode('group', attributes: {'if': test}, children: [a]), DesignNode('group', children: [b])]);
  }
  var from = 0;
  while (from < x.length && from < y.length && shape(x[from]) == shape(y[from])) { from++; }
  var end = 0;
  while (end < x.length - from && end < y.length - from && shape(x[x.length - 1 - end]) == shape(y[y.length - 1 - end])) { end++; }
  final mine = x.sublist(from, x.length - end), other = y.sublist(from, y.length - end);
  final middle = mine.length == 1 && other.length == 1 ? _either(test, mine.single, other.single)
      : DesignNode('choose', children: [DesignNode('group', attributes: {'if': test}, children: mine), DesignNode('group', children: other)]);
  return DesignNode(a.type, attributes: a.attributes, children: [...x.sublist(0, from), middle, ...x.sublist(x.length - end)]);
}

DesignNode _read(String source) {
  final v2 = RegExp(r'<report-layout\b[^>]*\bversion="2"').hasMatch(source);
  // Version 1 is a template, not XML: its Liquid is hidden before the XML is read, so a `<` in a condition or a quote
  // in an attribute cannot break it. Version 2 is XML throughout, its Liquid escaped like any other text.
  final pieces = <String>[];
  final xml = v2 ? source : source.replaceAllMapped(_liquid, (m) { pieces.add(m.group(0)!); return '\uE000${pieces.length - 1}\uE001'; });
  String shown(String s) => s.replaceAllMapped(_hidden, (m) => pieces[int.parse(m.group(1)!)]);
  final XmlElement top = XmlDocument.parse(xml).rootElement;

  DesignNode element(XmlElement e, String path) {
    final attributes = {for (final a in e.attributes) a.name.local: shown(a.value)};
    final type = e.name.local;
    if (textTypes.contains(type)) {
      if (e.childElements.isNotEmpty) throw DesignProblem(path, 'holds text, not elements');
      var text = shown(e.innerText);
      if (!v2) {
        // version 1 trims every line and drops the empty ones AFTER the data is filled in
        final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        text = lines.join('\n');
        if (type == 'markup' || lines.length > 1) attributes['skip-empty-lines'] = 'true';
      }
      return DesignNode(type, attributes: attributes, text: text);
    }
    return DesignNode(type, attributes: attributes, children: _fold(e, path, shown, element));
  }

  final design = element(top, root);
  design.attributes['version'] = '2';
  return design;
}

class _Open {
  _Open(this.tag, this.of, this.target);
  final String tag;
  final DesignNode of;
  List<DesignNode> target;
}

/// The children of [e]; a tag that stands between them becomes a property of what it encloses.
List<DesignNode> _fold(XmlElement e, String path, String Function(String) shown, DesignNode Function(XmlElement, String) element) {
  final out = <DesignNode>[];
  final open = <_Open>[];
  List<DesignNode> target() => open.isEmpty ? out : open.last.target;
  for (final child in e.children) {
    if (child is XmlElement) { target().add(element(child, '$path/${child.name.local}')); continue; }
    if (child is! XmlText && child is! XmlCDATA) continue;
    var text = child.value!;
    while (text.trim().isNotEmpty) {
      text = text.trimLeft();
      final hidden = _hidden.matchAsPrefix(text);
      if (hidden == null) throw DesignProblem(path, 'text outside an element: "${text.trim().split('\n').first}"');
      text = text.substring(hidden.end);
      final piece = shown(hidden.group(0)!);
      final tag = _tag.firstMatch(piece);
      switch (tag?.group(1)) {
        case 'for':
          final node = DesignNode('group', attributes: {'repeat': tag!.group(2)!});
          target().add(node);
          open.add(_Open('for', node, node.children));
        case 'if' || 'unless':
          final choice = DesignNode('choose');
          target().add(choice);
          final first = DesignNode('group', attributes: {'if': tag!.group(2)!});
          choice.children.add(first);
          final o = _Open(tag.group(1)!, choice, first.children);
          open.add(o);
          if (tag.group(1) == 'unless') { final other = DesignNode('group'); choice.children.add(other); o.target = other.children; }
        case 'elsif' || 'else' when open.isNotEmpty && open.last.of.type == 'choose':
          final next = DesignNode('group', attributes: {if (tag!.group(1) == 'elsif') 'if': tag.group(2)!});
          open.last.of.children.add(next);
          open.last.target = next.children;
        case 'endfor' || 'endif' || 'endunless' when open.isNotEmpty && open.last.tag == tag!.group(1)!.substring(3):
          open.removeLast();
        case 'assign' || 'capture' || 'comment' || null: // kept as it stands, in its place
          target().add(DesignNode('liquid', text: piece));
        default: throw DesignProblem(path, '$piece has no matching tag beside it, or stands around half an element');
      }
    }
  }
  if (open.isNotEmpty) throw DesignProblem(path, '{% ${open.last.tag} %} is not closed beside it');
  return [for (final n in out) _simple(n)];
}

/// A loop or a condition around exactly one element becomes that element's own property.
DesignNode _simple(DesignNode n) {
  final children = [for (final c in n.children) n.type == 'group' || n.type == 'choose' ? _simple(c) : c];
  n.children..clear()..addAll(children);
  if (n.type == 'choose') {
    if (n.children.length == 1) return n.children.single; // an if with no else
    return n;
  }
  if (n.type != 'group' || n.children.length != 1) return n;
  final only = n.children.single;
  final outer = n.attributes, inner = only.attributes;
  if (outer.isEmpty) return inner.containsKey('if') || inner.containsKey('repeat') ? n : only;
  // `repeat` is applied before `if`, so only that order may share one element
  final fits = !{'choose', 'liquid'}.contains(only.type) &&
      (outer.containsKey('repeat') ? !inner.containsKey('repeat') : !inner.containsKey('repeat') && !inner.containsKey('if'));
  if (!fits) return n;
  final merged = {...outer, ...inner};
  inner..clear()..addAll(merged);
  return only;
}

String _escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Writes version 2: always valid XML, one element a line, text exactly as it is.
String writeDesign(DesignNode design) {
  final b = StringBuffer();
  void write(DesignNode n, int depth) {
    final pad = '  ' * depth;
    b.write('$pad<${n.type}');
    n.attributes.forEach((k, v) => b.write(' $k="${_escape(v)}"'));
    if (n.text != null) {
      b.writeln('>${_escape(n.text!)}</${n.type}>');
    } else if (n.children.isEmpty) {
      b.writeln('/>');
    } else {
      b.writeln('>');
      for (final c in n.children) { write(c, depth + 1); }
      b.writeln('$pad</${n.type}>');
    }
  }
  write(design, 0);
  return b.toString();
}

/// The template the existing engine fills: the tags are put back, every element carries its number.
String compileDesign(DesignNode design, {Map<String, DesignNode>? numbered}) {
  final b = StringBuffer();
  var next = 0;
  String literal(String s) {
    final out = StringBuffer();
    var from = 0;
    for (final m in _liquid.allMatches(s)) { out..write(_escape(s.substring(from, m.start)))..write(m.group(0)); from = m.end; }
    return (out..write(_escape(s.substring(from)))).toString();
  }
  void emit(DesignNode n, {bool branch = false}) {
    if (n.type == 'liquid') { b.write(n.text); return; }
    final repeat = n.attributes['repeat'], test = branch ? null : n.attributes['if'];
    if (repeat != null) b.write('{% for $repeat %}');
    if (test != null) b.write('{% if $test %}');
    if (n.type == 'choose') {
      for (final (i, c) in n.children.indexed) {
        final when = c.attributes['if'];
        b.write(when == null ? '{% else %}' : '{% ${i == 0 ? 'if' : 'elsif'} $when %}');
        emit(c, branch: true);
      }
      b.write('{% endif %}');
    } else if (n.type == 'group') {
      n.children.forEach(emit);
    } else {
      final id = 'e${next++}';
      numbered?[id] = n;
      b.write('<${n.type}${n.type == root ? ' version="1"' : ' id="$id"'}');
      n.attributes.forEach((k, v) { if (k != 'repeat' && k != 'if' && k != 'version') b.write(' $k="${literal(v)}"'); });
      b.write('>');
      if (n.text != null) { b.write(literal(n.text!)); } else { n.children.forEach(emit); }
      b.write('</${n.type}>');
    }
    if (test != null) b.write('{% endif %}');
    if (repeat != null) b.write('{% endfor %}');
  }
  emit(design);
  return b.toString();
}

/// Every element, for counting and comparing.
Iterable<DesignNode> every(DesignNode n) sync* { yield n; for (final c in n.children) { yield* every(c); } }
String shape(DesignNode n) => '${n.type}${n.attributes}${n.text ?? ''}(${n.children.map(shape).join(',')})';
