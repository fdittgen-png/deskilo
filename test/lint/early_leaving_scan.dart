// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Finds in the source text the readings that ask their provider for more after a wait. Whoever opened the page may have
// left it by then: the provider is gone and the reading fails, although nothing is wrong with the data.

/// A piece of code that runs with a ref: its [name], the [ref] it asks and its [code], comments and texts blanked.
typedef ReadingBody = ({String name, String ref, String code});

/// [source] with every comment and text literal blanked, each character at its old place.
String codeOnly(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    final end = source.startsWith('//', i)
        ? _orEnd(source, source.indexOf('\n', i))
        : source[i] == "'" || source[i] == '"'
        ? _textEnd(source, i)
        : i;
    if (end == i) {
      out.write(source[i++]);
    } else {
      out.write(source.substring(i, end).replaceAll(RegExp('[^\n]'), ' '));
      i = end;
    }
  }
  return out.toString();
}

/// The end of [source] when a search found nothing.
int _orEnd(String source, int at) => at < 0 ? source.length : at;

/// Where the text literal that opens at [at] ends, with the code between its braces.
int _textEnd(String source, int at) {
  final raw = at > 0 && source[at - 1] == 'r';
  final quote = source.startsWith(source[at] * 3, at) ? source[at] * 3 : source[at];
  var i = at + quote.length;
  while (i < source.length) {
    if (source.startsWith(quote, i)) return i + quote.length;
    if (!raw && source[i] == r'\') {
      i += 2;
    } else if (!raw && source.startsWith(r'${', i)) {
      var depth = 0;
      do {
        if (source[i] == '{') depth++;
        if (source[i] == '}') depth--;
        i = source[i] == "'" || source[i] == '"' ? _textEnd(source, i) : i + 1;
      } while (depth > 0 && i < source.length || source[i - 1] == r'$');
    } else {
      i++;
    }
  }
  return source.length;
}

/// The place after the bracket that closes the one at [open].
int closeOf(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    if ('([{'.contains(code[i])) depth++;
    if (')]}'.contains(code[i]) && --depth == 0) return i + 1;
  }
  return code.length;
}

/// Where the part that starts at [from] ends: a block, or all up to the comma, semicolon or bracket after it.
int _partEnd(String code, int from) {
  var i = from;
  while (i < code.length && code[i].trim().isEmpty) {
    i++;
  }
  if (i < code.length && code[i] == '{') return closeOf(code, i);
  while (i < code.length && !',;)]}'.contains(code[i])) {
    i = '([{'.contains(code[i]) ? closeOf(code, i) : i + 1;
  }
  return i;
}

/// Where what is awaited at [from] ends: a name with its calls, its members and its types.
int _awaitedEnd(String code, int from) {
  final choice = RegExp(r'\s*switch\s*\(').matchAsPrefix(code, from);
  if (choice != null) return closeOf(code, code.indexOf('{', closeOf(code, choice.end - 1)));
  final part = RegExp(r'\s*(?:const\s+)?(?:[\w$]+|\.|\?\.|!(?!=))|\s*(?=[(\[{])');
  var i = from;
  var first = true;
  while (i < code.length) {
    final m = part.matchAsPrefix(code, i);
    // after a name only a member, a call or an index goes on
    if (m == null || (!first && m[0]!.trimLeft() != m[0] && RegExp(r'^\s+[\w$(\[{]').hasMatch(code.substring(i, m.end + 1)))) break;
    first = false;
    i = m.end;
    if (i < code.length && '([{'.contains(code[i])) i = closeOf(code, i);
    final types = RegExp(r'<[\w\s,<>?().{}]*>(?=\()').matchAsPrefix(code, i);
    if (types != null) i = types.end;
  }
  return i;
}

/// [code] with what readToEnd holds blanked: that has its provider until it is done.
String withoutHeld(String code) {
  var text = code;
  for (final m in RegExp(r'\breadToEnd\s*(?:<[^()]*>)?\(').allMatches(code)) {
    if (text[m.start] != 'r') continue;
    final end = closeOf(text, m.end - 1) - 1;
    text = text.replaceRange(m.end, end, ' ' * (end - m.end));
  }
  return text;
}

/// Whether [code] asks [ref] for more after a wait. What it hands to one of the [late] helpers counts as well.
bool asksLate(String code, String ref, {Set<String> late = const {}}) {
  var text = withoutHeld(code);
  // a function inside runs on its own: its waits do not stop this one
  for (final m in RegExp(r'\basync\b\s*(?:=>)?').allMatches(text)) {
    if (text[m.start] != 'a') continue;
    final inner = text.substring(m.end, _partEnd(text, m.end));
    if (asksLate(inner, ref, late: late)) return true;
    final end = m.end + inner.length;
    text = text.replaceRange(m.start, end, ' ' * (end - m.start));
  }
  if (late.any((helper) => RegExp('\\b$helper\\(\\s*$ref\\b').hasMatch(text))) return true;

  final waits = <({int start, int end, int until})>[];
  for (final m in RegExp(r'\bawait\b').allMatches(text)) {
    final statement = text.lastIndexOf(RegExp('[;{}]'), m.start) + 1;
    // nothing follows a return but the rest of its own statement
    final returns = RegExp(r'\breturn\b').hasMatch(text.substring(statement, m.start));
    waits.add((start: m.start, end: _awaitedEnd(text, m.end), until: returns ? _orEnd(text, text.indexOf(';', m.end)) : text.length));
  }
  if (waits.isEmpty) return false;
  final held = text.indexOf('$ref.keepAlive()');
  if (held >= 0 && held < waits.first.start) return false;
  final loops = [
    for (final m in RegExp(r'\b(?:for|while)\s*\(').allMatches(text))
      if (closeOf(text, m.end - 1) case final start) (start: start, end: _partEnd(text, start)),
  ];
  final looks = [for (final m in RegExp('\\b$ref\\s*\\.\\s*mounted\\b').allMatches(text)) m.start];

  for (final ask in RegExp('(?<![\\w.])$ref\\b(?!\\s*\\.\\s*mounted|\\s*:)').allMatches(text)) {
    final call = RegExp(r'(?:\s*\.\s*\w+)+\(').matchAsPrefix(text, ask.end);
    final asked = call != null ? closeOf(text, call.end - 1) : _partEnd(text, ask.end) + 1;
    bool looked(int from) => looks.any((l) => l > from && l < ask.start);
    if (waits.any((w) => w.end < asked && ask.start < w.until && !looked(w.end))) return true;
    for (final loop in loops) {
      if (ask.start < loop.start || ask.start > loop.end) continue;
      if (waits.any((w) => w.start > loop.start && w.start < loop.end) && !looked(loop.start)) return true;
    }
  }
  return false;
}

/// What the sources of the app say about their providers and the functions that ask for them.
class ReadingScan {
  /// Collects the readings of [sources], by path.
  ReadingScan(Map<String, String> sources) {
    for (final MapEntry(key: path, value: source) in sources.entries) {
      if (_declares.hasMatch(source)) _collect(path, codeOnly(source));
    }
  }

  /// What a file with a reading has somewhere.
  static final _declares = RegExp(r'\bRef ref\b|autoDispose|overrideWith\(|@[rR]iverpod\b|= \w*Provider\b');

  /// The readings that are let go with their last page.
  final List<({String path, ReadingBody body})> _shortLived = [];

  /// The providers that stay for as long as the app runs.
  final Set<String> _kept = {};

  /// The functions a reading hands its ref to.
  final List<({String path, ReadingBody body})> _helpers = [];

  /// The replacements of a provider, which live as long as the one they replace.
  final List<({String path, ReadingBody body})> _replaced = [];

  /// Collects what [code] at [path] declares.
  void _collect(String path, String code) {
    ReadingBody bodyAt(String name, String ref, int from, int to) => (name: name, ref: ref, code: code.substring(from, to));

    for (final m in RegExp(
      r'^(?:final|const)[^=;]*?\b(\w+)\s*=\s*(?:Async|Future|Stream)?(?:Notifier)?Provider\b(\s*\.\s*autoDispose)?(?:\s*\.\s*family)?',
      multiLine: true,
    ).allMatches(code)) {
      if (m[2] == null) {
        _kept.add(m[1]!);
        continue;
      }
      final closure = _closureIn(code, _typesEnd(code, m.end));
      if (closure == null) continue;
      _shortLived.add((path: path, body: bodyAt(m[1]!, closure[1]!, closure.end, _bodyEnd(code, closure.end))));
    }

    for (final m in RegExp(r'\b(\w+)(?:\([^()]*\))?\s*\.overrideWith\(\s*(?:\(\s*(\w+)[^()]*\)\s*(?=async|=>|\{)|(\w+)\s*\))').allMatches(code)) {
      final tearOff = m[3];
      _replaced.add((
        path: path,
        body: tearOff != null
            ? (name: m[1]!, ref: 'ref', code: ' $tearOff(ref)')
            : bodyAt(m[1]!, m[2]!, m.end, _bodyEnd(code, m.end)),
      ));
    }

    for (final m in RegExp(r'@Riverpod\([^)]*keepAlive:\s*true[^)]*\)[^;{}=]*?\b(\w+)\(\s*Ref\b').allMatches(code)) {
      _kept.add('${m[1]}Provider');
    }
    final annotated = RegExp(r'@[rR]iverpod\b(\([^)]*\))?\s*(?:@\w+(?:\([^)]*\))?\s*)*');
    for (final m in RegExp(r'^(?:Future|FutureOr|Stream)<[^;{}=]*?>\s+(\w+)\(\s*Ref\s+(\w+)', multiLine: true).allMatches(code)) {
      final from = closeOf(code, code.indexOf('(', m.start + m[0]!.lastIndexOf('(')));
      final reading = (path: path, body: bodyAt(m[1]!, m[2]!, from, _bodyEnd(code, from)));
      final mark = annotated.allMatches(code.substring(m.start < 200 ? 0 : m.start - 200, m.start)).lastOrNull;
      if (mark == null || mark.end != (m.start < 200 ? m.start : 200)) {
        _helpers.add(reading);
      } else if (!_kept.contains('${m[1]}Provider')) {
        _shortLived.add(reading);
      }
    }

    final own = {for (final m in RegExp(r'NotifierProvider\s*\.\s*autoDispose(?:\s*\.\s*family)?\s*<\s*(\w+)').allMatches(code)) m[1]!};
    for (final m in RegExp(r'(@[rR]iverpod\b(?:\([^)]*\))?\s*)?class\s+(\w+)\s+extends\b[^{]*(?=\{)').allMatches(code)) {
      if (m[1] == null ? !own.contains(m[2]) : m[1]!.contains(RegExp(r'keepAlive:\s*true'))) continue;
      final body = code.substring(m.end, closeOf(code, m.end));
      final build = RegExp(r'\bbuild\(').firstMatch(body);
      if (build == null) continue;
      final from = closeOf(body, build.end - 1);
      _shortLived.add((path: path, body: (name: m[2]!, ref: 'ref', code: body.substring(from, _bodyEnd(body, from)))));
    }
  }

  /// The function that reads, among the arguments that open at [open]; named ones such as its name may stand before it.
  static Match? _closureIn(String code, int open) {
    final function = RegExp(r'\s*\(\s*(\w+)[^()]*\)\s*(?=async|=>|\{)');
    final end = closeOf(code, open) - 1;
    for (var i = open + 1; i < end; i = _partEnd(code, i) + 1) {
      final found = function.matchAsPrefix(code, i);
      if (found != null) return found;
    }
    return null;
  }

  /// Where the types that may stand at [from] end.
  static int _typesEnd(String code, int from) {
    var depth = 0;
    for (var i = from; i < code.length; i++) {
      if (code[i] == '<') depth++;
      if (code[i] == '>') depth--;
      if (code[i] == '(' && depth == 0) return i;
    }
    return code.length;
  }

  /// Where the body that starts at [from], a block or an arrow, ends.
  static int _bodyEnd(String code, int from) {
    final mark = RegExp(r'\s*(?:async\*?)?\s*(?:=>)?').matchAsPrefix(code, from)!;
    return _partEnd(code, mark.end);
  }

  /// Each reading that may ask a provider that is gone, as `path: name`.
  List<String> findings() {
    // a function that hands its ref on to a late one is late itself; a private one is known in its own file only
    final all = <String>{}, own = <String, Set<String>>{};
    Set<String> known(String path) => {...all, ...?own[path]};
    for (var found = true; found;) {
      found = false;
      for (final (:path, :body) in _helpers) {
        final names = body.name.startsWith('_') ? own.putIfAbsent(path, () => {}) : all;
        if (names.contains(body.name) || !asksLate(_unmarked(body.code), body.ref, late: known(path))) continue;
        found = names.add(body.name);
      }
    }
    return [
      for (final r in [..._shortLived, ..._replaced.where((r) => !_kept.contains(r.body.name))])
        if (asksLate(_unmarked(r.body.code), r.body.ref, late: known(r.path))) '${r.path}: ${r.body.name}',
    ]..sort();
  }

  /// [code] without the mark that it waits, so its own waits are its own.
  static String _unmarked(String code) => code.replaceFirst(RegExp(r'^\s*async\b\*?'), '');
}
