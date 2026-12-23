// PROTOTYPE: a band design (text with a line grammar) becomes elements. What cannot is kept as <markup>, word for word.
import 'proto_design.dart';

final _tag = RegExp(r'\{%-?\s*(\w+)\s*(.*?)\s*-?%\}', dotAll: true);
const _opens = {'for', 'if', 'unless', 'case'};
const _closes = {'endfor', 'endif', 'endunless', 'endcase'};

/// Margins in points of the paper the bands print on today: a letter 48 and 44, an invoice 20 mm.
DesignNode designFromBands({required String header, required String continuation, required String body, required String footer, String side = '48pt', String edge = '44pt'}) =>
    DesignNode('report-layout', attributes: {'version': '2', 'page': 'A4', 'margin': side, 'margin-top': edge, 'margin-bottom': edge}, children: [
      DesignNode('header', children: elementsOf(header)),
      // without a strip of its own a document names itself on the pages after the first
      DesignNode('continuation', children: continuation.trim().isNotEmpty ? elementsOf(continuation) : [DesignNode('text', attributes: {'size': '9pt'}, text: '{{ document_title }}'), DesignNode('rule', attributes: {'thickness': '1pt'})]),
      DesignNode('body', children: elementsOf(body)),
      DesignNode('footer', children: elementsOf(footer)),
    ]);

/// One thing on a line of its own: an opening or closing tag, or the text of the line.
class _Piece {
  _Piece.open(this.tag, this.source) : line = null, kind = 'open';
  _Piece.middle(this.tag, this.source) : line = null, kind = 'middle';
  _Piece.close(this.source) : line = null, tag = null, kind = 'close';
  _Piece.line(this.line) : tag = null, source = '', kind = 'line';
  final String kind, source;
  final (String, String)? tag;
  final String? line;
}

/// The lines of a band with the tags that span lines set apart; null when a tag cuts a line in two.
List<_Piece>? _pieces(String band) {
  final out = <_Piece>[];
  for (final raw in band.split('\n')) {
    final tags = _tag.allMatches(raw).toList();
    // which tags are closed on this line
    final open = <int>[], own = <int>{};
    for (final (i, t) in tags.indexed) {
      if (_opens.contains(t[1])) open.add(i);
      if (_closes.contains(t[1]) && open.isNotEmpty) own.addAll([open.removeLast(), i]);
    }
    // an else belongs to the innermost block open there
    final stack = <bool>[];
    for (final (i, t) in tags.indexed) {
      if (_opens.contains(t[1])) stack.add(own.contains(i));
      if (_closes.contains(t[1]) && stack.isNotEmpty) stack.removeLast();
      if ((t[1] == 'else' || t[1] == 'elsif') && stack.isNotEmpty && stack.last) own.add(i);
      if (!_opens.contains(t[1]) && !_closes.contains(t[1]) && t[1] != 'else' && t[1] != 'elsif') own.add(i);
    }
    final before = <_Piece>[], after = <_Piece>[];
    var from = 0, to = raw.length;
    var text = false;
    for (final (i, t) in tags.indexed) {
      if (raw.substring(i == 0 ? 0 : tags[i - 1].end, t.start).trim().isNotEmpty) text = true;
      if (own.contains(i)) { text = true; continue; }
      final piece = _opens.contains(t[1]) ? _Piece.open((t[1]!, t[2]!), t[0]!) : _closes.contains(t[1]) ? _Piece.close(t[0]!) : _Piece.middle((t[1]!, t[2]!), t[0]!);
      if (!text) { before.add(piece); from = t.end; continue; }
      if (piece.kind == 'middle') {
        out..addAll(before)..add(_Piece.line(raw.substring(from, after.isEmpty ? t.start : to)))..addAll(after)..add(piece);
        before.clear(); after.clear(); from = t.end; to = raw.length; text = false;
        continue;
      }
      if (raw.substring(t.end).replaceAll(_tag, '').trim().isNotEmpty) return null;
      if (after.isEmpty) to = t.start;
      after.add(piece);
    }
    out..addAll(before)..add(_Piece.line(raw.substring(from, to)))..addAll(after);
  }
  return out;
}

class _Block {
  _Block(this.source, [this.tag]);
  final String source;
  final (String, String)? tag; // what opened it
  final nodes = <DesignNode>[];
  final branches = <(String?, List<DesignNode>)>[];
}

List<DesignNode> elementsOf(String band) {
  if (band.trim().isEmpty) return const [];
  final pieces = _pieces(band);
  if (pieces == null) return [DesignNode('markup', text: band)];
  final stack = [_Block('')];
  final columns = <(_Block, List<List<DesignNode>>)>[]; // an open ::: with its finished columns
  for (final p in pieces) {
    switch (p.kind) {
      case 'open':
        if (p.tag!.$1 == 'case') return [DesignNode('markup', text: band)];
        stack.add(_Block(p.source, p.tag));
      case 'middle':
        final b = stack.last;
        b.branches.add((b.branches.isEmpty ? b.tag!.$2 : b.source2, [...b.nodes]));
        b.nodes.clear();
        b.source2 = p.tag!.$1 == 'else' ? null : p.tag!.$2;
      case 'close':
        if (stack.length < 2 || columns.any((c) => c.$1 == stack.last)) return [DesignNode('markup', text: band)];
        final b = stack.removeLast();
        stack.last.nodes.add(_closed(b));
      default:
        final line = p.line!.trim();
        final into = stack.last.nodes;
        if (line == ':::') {
          if (columns.isNotEmpty && columns.last.$1 == stack.last) {
            final (block, done) = columns.removeLast();
            done.add(block.nodes);
            stack.removeLast();
            stack.last.nodes.add(DesignNode('columns', children: [for (final c in done) DesignNode('column', children: joined(c))]));
          } else {
            final block = _Block(':::');
            stack.add(block);
            columns.add((block, []));
          }
        } else if (line == '|||' && columns.isNotEmpty && columns.last.$1 == stack.last) {
          columns.last.$2.add([...stack.last.nodes]);
          stack.last.nodes.clear();
        } else {
          final nodes = lineNodes(line);
          if (nodes == null) return [DesignNode('markup', text: band)];
          into.addAll(nodes);
        }
    }
  }
  if (stack.length != 1) return [DesignNode('markup', text: band)];
  return joined(stack.single.nodes);
}

final _next = Expando<String>();
extension on _Block {
  String? get source2 => _next[this];
  set source2(String? v) => _next[this] = v;
}

DesignNode _closed(_Block b) {
  final (word, rest) = b.tag!;
  if (word == 'for') return DesignNode('group', attributes: {'repeat': rest}, children: [...b.nodes]);
  if (b.branches.isEmpty) return DesignNode('group', attributes: {'if': word == 'unless' ? '$rest == false' : rest}, children: [...b.nodes]);
  b.branches.add((b.source2, [...b.nodes]));
  return DesignNode('choose', children: [for (final (test, nodes) in b.branches) DesignNode('group', attributes: {if (test != null) 'if': test}, children: joined(nodes))]);
}

/// The elements of one line, or null when they depend on the data.
List<DesignNode>? lineNodes(String line) {
  if (line.isEmpty) return [DesignNode('spacer', attributes: {'size': '8pt', 'collapse': 'true'})];
  // the whole line under one condition
  final tags = _tag.allMatches(line).toList();
  if (tags.isNotEmpty && tags.first.start == 0 && tags.first[1] == 'if' && tags.last.end == line.length && tags.last[1] == 'endif') {
    var depth = 0;
    final cuts = <(String?, int, int)>[]; // condition, from, to
    var when = tags.first[2] as String?, from = tags.first.end;
    var whole = true;
    for (final t in tags) {
      if (_opens.contains(t[1])) depth++;
      if ((t[1] == 'else' || t[1] == 'elsif') && depth == 1) { cuts.add((when, from, t.start)); when = t[1] == 'else' ? null : t[2]; from = t.end; }
      if (_closes.contains(t[1]) && --depth == 0) { if (t != tags.last) whole = false; cuts.add((when, from, t.start)); }
    }
    if (whole) {
      final parts = [for (final (c, a, z) in cuts) (c, line.substring(a, z).trim().isEmpty ? <DesignNode>[] : lineNodes(line.substring(a, z).trim()))];
      if (parts.any((p) => p.$2 == null)) return null;
      if (parts.length == 1) return [DesignNode('group', attributes: {'if': parts.single.$1!}, children: parts.single.$2!)];
      return [DesignNode('choose', children: [for (final (c, n) in parts) DesignNode('group', attributes: {if (c != null) 'if': c}, children: n!)])];
    }
  }
  // a condition that decides on the marker at the start, on a cell or on the bold is not one element
  final hidden = <String>[];
  final plain = line.replaceAllMapped(RegExp(r'\{%.*?%\}|\{\{.*?\}\}'), (m) { hidden.add(m[0]!); return '\uE100${hidden.length - 1}\uE101'; });
  String shown(String s) => s.replaceAllMapped(RegExp('\uE100(\\d+)\uE101'), (m) => hidden[int.parse(m[1]!)]);
  var depth = 0;
  for (final m in RegExp('\uE100(\\d+)\uE101|\\||\\*\\*').allMatches(plain)) {
    if (m[1] == null) { if (depth > 0) return null; continue; }
    final t = _tag.firstMatch(hidden[int.parse(m[1]!)]);
    if (t != null && _opens.contains(t[1])) { if (m.start == 0 && RegExp(r'^\s*(=|#|>|!\[)').hasMatch(plain.substring(m.end))) return null; depth++; }
    if (t != null && _closes.contains(t[1])) depth--;
  }
  String text(String s) => shown(s.replaceAll('**', '').trim());
  DesignNode t(String s, Map<String, String> a) => DesignNode('text', attributes: a, text: text(s));
  if (plain == '---') return [DesignNode('rule')];
  if (plain.startsWith('## ')) return [t(plain.substring(3), {'style': 'subheading', 'caps': 'true', 'space-before': '6pt', 'space-after': '3pt'})];
  if (plain.startsWith('# ')) return [t(plain.substring(2), {'style': 'heading', 'space-after': '4pt'})];
  if (plain.startsWith('> ')) return [t(plain.substring(2), {'style': 'small'})];
  if (plain.startsWith('![') && plain.endsWith(']')) {
    final p = plain.substring(2, plain.length - 1).split('|').map((s) => shown(s.trim())).toList();
    const heights = {'s': '40pt', 'm': '64pt', 'l': '96pt', 'xl': '300pt'};
    return [DesignNode('image', attributes: {'name': p.first, 'h': heights[p.length > 1 ? p[1] : 'm'] ?? '64pt', if (p.length > 2 && p[2] != 'left') 'align': p[2], 'space-before': '4pt', 'space-after': '4pt'})];
  }
  if (!plain.contains('|')) return [t(plain, {})];
  final marked = plain.startsWith('= ');
  final cells = (marked ? plain.substring(2) : plain).split('|').map((c) => c.trim()).toList();
  final filled = cells.where((c) => c.isNotEmpty);
  final strong = marked || filled.isNotEmpty && filled.every((c) => c.length > 4 && c.startsWith('**') && c.endsWith('**'));
  return [DesignNode('row', attributes: {if (strong) 'bold': 'true'}, children: [for (final c in cells) DesignNode('cell', text: text(c))])];
}

/// How many cells every row in [n] has, or null when it holds anything but rows of one width.
int? _cellsOf(DesignNode n) {
  if (n.type == 'row') return n.children.length;
  if (n.type != 'group' && n.type != 'choose') return null;
  final counts = {for (final c in n.children) if (c.type != 'spacer') _cellsOf(c)};
  return counts.length == 1 ? counts.single : null;
}

DesignNode _withoutGaps(DesignNode n) => n.type == 'row' ? n : DesignNode(n.type, attributes: n.attributes, children: [for (final c in n.children) if (c.type != 'spacer') _withoutGaps(c)]);

/// Rows that follow each other become one table; a group around one element gives it its condition.
List<DesignNode> joined(List<DesignNode> nodes) {
  final out = <DesignNode>[];
  int? open;
  for (final n in nodes) {
    final cells = _cellsOf(n);
    if (cells == null) {
      open = null;
      final inner = n.type == 'group' ? DesignNode('group', attributes: n.attributes, children: joined(n.children)) : n;
      if (inner.type == 'group' && inner.children.isEmpty) continue;
      out.add(inner);
      continue;
    }
    if (open != cells) {
      open = cells;
      out.add(DesignNode('table', attributes: {'gap': '12pt'}, children: [
        DesignNode('col', attributes: {'w': 'rest'}),
        for (var i = 1; i < cells; i++) DesignNode('col', attributes: {'w': 'auto', 'align': 'right'}),
      ]));
    }
    out.last.children.add(_withoutGaps(n));
  }
  return out;
}
