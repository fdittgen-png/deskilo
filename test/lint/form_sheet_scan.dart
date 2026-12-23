// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads the source of the forms, tasks and dialogs for the scope rules
// (form_sheet_scope_test.dart). It works on text: brackets are matched, strings
// and comments are blanked out, and no type is resolved.
//
// A page that opens a task may be built again while the task is open. What runs
// then must not go through that page's `WidgetRef` or `BuildContext`, neither
// directly nor through an object that carries them.

/// Strings and comments blanked out, so the offsets stay those of the code.
final _noise = RegExp(
  r"'''[\s\S]*?'''|" r'"""[\s\S]*?"""|' r"'(?:\\.|[^'\\\n])*'|"
  r'"(?:\\.|[^"\\\n])*"|//[^\n]*',
);

/// [source] without the text of its strings and comments, at the same offsets.
String codeOnly(String source) =>
    source.replaceAllMapped(_noise, (m) => ' ' * m.group(0)!.length);

/// The end of the bracketed region opened at [open] (its closing bracket + 1).
int closeOf(String code, int open) {
  final opening = code[open];
  final closing = opening == '(' ? ')' : '}';
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    if (code[i] == opening) depth++;
    if (code[i] == closing && --depth == 0) return i + 1;
  }
  return code.length;
}

/// The end of the expression body that starts at [from]: the first `,`, `)`,
/// `]`, `}` or `;` outside the brackets it opens.
int expressionEnd(String code, int from) {
  var depth = 0;
  for (var i = from; i < code.length; i++) {
    final c = code[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c) && --depth < 0) return i;
    if ((c == ',' || c == ';') && depth == 0) return i;
  }
  return code.length;
}

/// A closure that declares its own [name]: `(context, ref, _) =>` or `{`.
RegExp ownClosure(String name) => RegExp(
  r'\(([^().]*\b' '$name' r'\b[^().]*)\)\s*(?:async\s*)?(=>|\{)',
);

/// [region] with the closures that declare their own name ([own]) blanked out.
String withoutOwn(String region, RegExp own) {
  var out = region;
  for (final m in own.allMatches(region)) {
    final end = m.group(2) == '{'
        ? closeOf(region, m.end - 1)
        : expressionEnd(region, m.end);
    out = out.replaceRange(m.start, end, ' ' * (end - m.start));
  }
  return out;
}

/// A closure's start: its parameters, then `=>` or a block (`async` or not).
/// What a keyword opens (`if (…) {`, `switch (…) {`) is not one.
final _closure = RegExp(
  r'(?<!\b(?:if|for|while|switch|catch)\s*)\([^()]*\)\s*(?:async\*?\s*|sync\*\s*)?(=>|\{)',
);

/// Which offsets of [region] lie in a closure: what runs after the opening.
List<bool> closureMask(String region) {
  final mask = List.filled(region.length, false);
  for (final m in _closure.allMatches(region)) {
    final end = m.group(1) == '{'
        ? closeOf(region, m.end - 1)
        : expressionEnd(region, m.end);
    mask.fillRange(m.end, end, true);
  }
  return mask;
}

/// The uses of [name] in the closures of [region]: what runs after the sheet
/// opened. An argument read while the sheet is made (its labels) is not one.
int inClosures(String region, RegExp name) {
  final mask = closureMask(region);
  return name.allMatches(region).where((u) => mask[u.start]).length;
}

/// [region] (a call's brackets) with its first argument blanked out: the
/// `context` a sheet is opened from is the page's by design.
String withoutOpener(String region) {
  final end = expressionEnd(region, 1);
  return region.replaceRange(1, end, ' ' * (end - 1));
}

/// A use of [name] that is no member of something else, no named argument's
/// label and, for a context, more than asking whether it is still mounted.
RegExp _useOf(String name) => RegExp(
  r'(?:(?<![\w.$])|(?<=\bthis\.))' '$name' r'\b(?!\s*\.\s*mounted\b)(?!(?<=[(,{]\s*\w+)\s*:)',
);

/// The object itself, handed on.
final _self = RegExp(r'(?<![\w.$])this\b(?!\s*\.)');

final _declaration = RegExp(
  r'^ {0,8}(?:(?:abstract|base|final|interface|sealed)\s+)*(?:class|mixin)\s+(\w+)([^{;]*)\{',
  multiLine: true,
);

/// A widget or a state: its scope is its own, and lives where it is shown.
final _widget = RegExp(r'\bextends\s+\w*(?:Widget|State|Sheet)\b');

/// The scopes themselves, and the state of a page, whose `context` and `ref` are
/// the page's.
const _scopeTypes = ['WidgetRef', 'BuildContext', r'(?:Consumer)?State(?:<\w+>)?'];

/// A type's name.
final _typeName = RegExp(r'(?<![\w$])_?[A-Z]\w*');

/// The members of one class, or the free functions of one file.
class _CodeBody {
  _CodeBody(this.path, this.code, this.name, this.body);

  /// The file and its [code], and the class's name.
  final String path, code, name;

  /// The code between its brackets, these included.
  final String body;

  /// The types it names.
  late final Set<String> _types = {for (final m in _typeName.allMatches(body)) m.group(0)!};

  /// The body with everything inside its members' brackets blanked out.
  late final String _outline = () {
    final out = StringBuffer();
    var depth = 0;
    for (var i = 0; i < body.length; i++) {
      final c = body[i];
      if (')]}'.contains(c)) depth--;
      out.write(depth <= 1 || c == '\n' ? c : ' ');
      if ('([{'.contains(c)) depth++;
    }
    return out.toString();
  }();

  /// Its constructors, with their parameters, initializers and bodies.
  late final String _constructors = [
    for (final m in RegExp(r'(?<![\w.])' '$name' r'(?:\.\w+)?\(').allMatches(_outline))
      if (closeOf(body, m.end - 1) case final close)
        if (body.substring(close).trimLeft().startsWith(RegExp('[:;{]')))
          body.substring(m.start, _memberEnd(close)),
  ].join('\n');

  /// The end of the member whose parameters end at [from].
  int _memberEnd(int from) {
    for (var i = from; i < body.length; i++) {
      if (_outline[i] == ';') return i;
      if (_outline[i] == '{') return closeOf(body, i);
    }
    return body.length;
  }

  /// The fields that hold a page's scope, or an object of [carriers] that does.
  ///
  /// A field its constructor does not fill is the task's own, but only where a
  /// task is opened with a scope: that is where it gets its value.
  Set<String> scopeFields(Set<String> carriers) {
    if (!_types.any((t) => carriers.contains(t) || const {'WidgetRef', 'BuildContext', 'State', 'ConsumerState'}.contains(t))) {
      return const {};
    }
    final scope = '(?:${[..._scopeTypes, ...carriers].join('|')})';
    final field = RegExp(
      r'(?:^|;) {0,12}(?:late +)?(?:final +)?'
      '(?:$scope\\??|\\([^;=]*?\\b$scope\\b[^;=]*?\\)\\??)'
      r'\s+(\w+) *[;=]',
      multiLine: true,
    );
    return {
      for (final m in field.allMatches(_recordOutline))
        if (_filledByConstructor(m.group(1)!) || !code.contains('showScopedFormSheet'))
          m.group(1)!,
    };
  }

  /// The body with the blocks of its members blanked out, records kept: the
  /// braces of a record's named fields stand in its round brackets.
  late final String _recordOutline = () {
    final out = StringBuffer();
    final blocks = <bool>[];
    var depth = 0;
    for (var i = 0; i < body.length; i++) {
      final c = body[i];
      if (c == '}' && blocks.isNotEmpty && blocks.removeLast()) depth--;
      out.write(depth <= 1 || c == '\n' ? c : ' ');
      if (c == '{') {
        blocks.add(i == 0 || body[i - 1] != '(');
        if (blocks.last) depth++;
      }
    }
    return out.toString();
  }();

  bool _filledByConstructor(String field) => RegExp(
    r'\bthis\.' '$field' r'\b|(?<![\w.])' '$field' r'\s*=(?!=)',
  ).hasMatch(_constructors);

  /// Its methods, getters and fields read on first use: the name, whether it is
  /// called, and where its code lies in [body], parameters included.
  late final List<({String name, bool called, int start, int end})> _members = [
    for (final m in RegExp(r'(?<![\w.])(\w+)\s*(?:<[^(){};=]*>)?\(').allMatches(_outline))
      if (m.group(1) != name && !_insideMember(m.start))
        if (closeOf(body, m.end - 1) case final close)
          if (RegExp(r'\s*(?:async\*?\s*|sync\*\s*)?(=>|\{)').matchAsPrefix(body, close) case final b?)
            (name: m.group(1)!, called: true, start: m.start, end: _bodyEnd(b)),
    for (final m in RegExp(r'\bget\s+(\w+)\s*(?:async\s*)?(=>|\{)').allMatches(_outline))
      (name: m.group(1)!, called: false, start: m.start, end: _bodyEnd(m)),
    for (final m in RegExp(r'\blate\s+[^;=]*?(\w+)\s*=(?!=)').allMatches(_outline))
      (name: m.group(1)!, called: false, start: m.start, end: expressionEnd(body, m.end)),
  ];

  /// The end of the body whose `=>` or `{` ends the match [head].
  int _bodyEnd(Match head) =>
      body[head.end - 1] == '{' ? closeOf(body, head.end - 1) : expressionEnd(body, head.end);

  /// Whether what stands at [at] belongs to the value or body of a member that
  /// began before it, not to a declaration of its own.
  bool _insideMember(int at) {
    final from = _outline.lastIndexOf(RegExp('[;{}]'), at) + 1;
    return _outline.substring(from, at).contains(RegExp(r'=>|=(?!=)|:'));
  }

  /// The members that go through a page's scope, themselves or by another one.
  Map<String, bool> _scoped(Set<String> fields) {
    final found = <String, bool>{};
    for (var grew = true; grew;) {
      grew = false;
      for (final m in _members) {
        if (found.containsKey(m.name)) continue;
        if (_uses(body.substring(m.start, m.end), {...fields, ...found.keys}).isEmpty) continue;
        found[m.name] = m.called;
        grew = true;
      }
    }
    return found;
  }

  /// What a task opened here runs through while it is open: of [fields], itself
  /// or through a member, and of what a member is given or makes that is one of
  /// the [types].
  List<String> openTaskUses(Set<String> fields, Iterable<String> types, RegExp opener) {
    if (!opener.hasMatch(body)) return const [];
    final members = _scoped(fields);
    final names = {...fields, ...members.keys};
    final seen = <int, String>{};
    for (final member in _members) {
      final text = body.substring(member.start, member.end);
      if (!opener.hasMatch(text)) continue;
      final uses = _uses(text, names, self: true)
        ..addAll(_uses(text, _scopesOf(text, types), own: true));
      for (final m in opener.allMatches(text)) {
        final open = m.end - 1;
        final end = closeOf(text, open);
        final from = m.group(1)!.startsWith('show') ? expressionEnd(text, open + 1) : open;
        final mask = closureMask(text.substring(open, end));
        for (final (:name, :at, end: useEnd) in uses) {
          if (at < from || at >= end) continue;
          final handed = name == 'this' ||
              (members[name] ?? false) && !text.substring(useEnd).trimLeft().startsWith('(');
          if (mask[at - open] || handed) seen[member.start + at] = '${m.group(1)}: $name';
        }
      }
    }
    return [for (final at in seen.keys.toList()..sort()) seen[at]!];
  }
}

/// The uses of [names] in the member [text], those of a parameter or a local of
/// the same name left out; with [self] also the object itself.
List<({String name, int at, int end})> _uses(
  String text,
  Set<String> names, {
  bool self = false,
  bool own = false,
}) {
  final open = text.indexOf('(');
  final parameters = open < 0 || text.substring(0, open).contains(RegExp('=|{'))
      ? ''
      : text.substring(open, closeOf(text, open));
  // A parameter of its own is looked for behind the head that declares it.
  final read = own && open >= 0
      ? text.replaceRange(open, open + parameters.length, ' ' * parameters.length)
      : text;
  return [
    for (final name in names)
      if (!RegExp(r'\b(?:final|var|BuildContext|WidgetRef)\s+' '$name' r'\s*=(?!=)').hasMatch(text) &&
          (own || !RegExp(r'[\w>?]\s+' '$name' r'\s*[,)}\]=]').hasMatch(parameters)))
        for (final m in _useOf(name).allMatches(withoutOwn(read, ownClosure(name))))
          // The member's own name at its head is no use of it.
          if (m.start > 0) (name: name, at: m.start, end: m.end),
    if (self)
      for (final m in _self.allMatches(text)) (name: 'this', at: m.start, end: m.end),
  ];
}

/// What the member [text] is given, makes or takes apart that is one of [types].
Set<String> _scopesOf(String text, Iterable<String> types) {
  final type = '(?:${types.join('|')})';
  final open = text.indexOf('(');
  final parameters = open < 0 ? '' : text.substring(open, closeOf(text, open));
  return {
    for (final m in RegExp('\\b$type' r'\??\s+(\w+)').allMatches(parameters)) m.group(1)!,
    for (final m in RegExp(r'\b(?:final|var)\s+(\w+)\s*=\s*(?:const\s+)?' '$type' r'\(').allMatches(text))
      m.group(1)!,
    for (final m in RegExp(r'\bfinal\s+' '$type' r'\(([^()]*)\)\s*=').allMatches(text))
      for (final n in RegExp(r':\s*(?:final\s+)?(\w+)').allMatches(m.group(1)!)) n.group(1)!,
  };
}

/// Whether every [name] is made while a form, task or dialog is open: in what
/// is shown there, or by a widget (or its state) that is only shown there. What
/// it keeps is then the open task's own scope.
bool _madeByOpenTask(String name, String path, Map<String, String> codes, RegExp opener, {bool deep = true}) {
  final made = RegExp(r'(?<![\w.])' '$name' r'(?:\.\w+)?\(');
  var found = false;
  for (final MapEntry(key: file, value: code) in codes.entries) {
    if (name.startsWith('_') && file != path || !code.contains(name)) continue;
    final open = [for (final m in opener.allMatches(code)) (m.end - 1, closeOf(code, m.end - 1))];
    final classes = [
      for (final m in _declaration.allMatches(code))
        (name: m.group(1)!, head: m.group(2)!, start: m.end - 1, end: closeOf(code, m.end - 1)),
    ];
    for (final m in made.allMatches(code)) {
      final within = classes.where((c) => c.start < m.start && m.start < c.end).firstOrNull;
      if (within?.name == name) continue;
      found = true;
      if (open.any((r) => r.$1 < m.start && m.start < r.$2)) continue;
      if (!deep || within == null) return false;
      final shown = RegExp(r'State<(\w+)>').firstMatch(within.head)?.group(1) ?? within.name;
      if (!_madeByOpenTask(shown, file, codes, opener, deep: false)) return false;
    }
  }
  return found;
}

/// [code] with its classes blanked out, in brackets like the body of one.
String _freeFunctions(String code) {
  final out = StringBuffer('{');
  var from = 0;
  for (final m in _declaration.allMatches(code)) {
    if (m.start < from) continue;
    out.write(code.substring(from, m.start));
    from = closeOf(code, m.end - 1);
  }
  out.write(code.substring(from));
  return '$out}';
}

/// The code of [sources] (path -> source) that goes through a page's scope while
/// a form, task or dialog it opened is open: `path Class` (or `path functions`)
/// -> each use, as `opener: member`.
///
/// Counted is a class that is no widget and no state and keeps a `WidgetRef`, a
/// `BuildContext` or the state of a page, in a field, a record or another such
/// class; and whoever uses an object of such a class in a task it opens. Not
/// seen: a bare `WidgetRef` a widget or a function closes over (the count of the
/// form sheets sees it there), and what a called function does with an argument.
Map<String, List<String>> openTasksThroughThePage(Map<String, String> sources) {
  final plain = <_CodeBody>[];
  final others = <_CodeBody>[];
  final codes = <String, String>{};
  final forms = <String>{'AppFormSheet'};
  for (final MapEntry(key: path, value: source) in sources.entries) {
    final code = codeOnly(source);
    for (final m in _declaration.allMatches(code)) {
      final start = m.end - 1;
      final end = closeOf(code, start);
      if (m.group(2)!.contains(RegExp(r'\bextends\s+AppFormSheet\b'))) forms.add(m.group(1)!);
      (_widget.hasMatch(m.group(2)!) ? others : plain)
          .add(_CodeBody(path, code, m.group(1)!, code.substring(start, end)));
    }
    codes[path] = code;
  }
  // An object that carries one that carries a scope is found on a later round.
  final carriers = <String>{};
  for (var grew = true; grew;) {
    final next = {
      for (final c in plain)
        if (c.scopeFields(carriers).isNotEmpty) c.name,
    };
    grew = next.length > carriers.length;
    carriers.addAll(next);
  }
  final opener = RegExp(
    r'(?<![\w$])(show(?!SnackBar\b)[A-Z]\w*|' '${forms.join('|')}' r')\s*(?:<[^(){};]*>)?\(',
  );
  bool carries(String code) => carriers.any(code.contains);
  final using = {
    for (final MapEntry(key: path, value: code) in codes.entries)
      if (_typeName.allMatches(code).any((m) => carriers.contains(m.group(0)))) path,
  };
  return {
    for (final c in plain)
      if (c.scopeFields(carriers) case final fields when fields.isNotEmpty || carries(c.body))
        if (c.openTaskUses(fields, [if (fields.isNotEmpty) ..._scopeTypes, ...carriers], opener) case final uses
            when uses.isNotEmpty && !_madeByOpenTask(c.name, c.path, codes, opener))
          '${c.path} ${c.name}': uses,
    if (carriers.isNotEmpty)
      for (final c in [
        for (final c in others)
          if (using.contains(c.path) && carries(c.body)) c,
        for (final MapEntry(key: path, value: code) in codes.entries)
          if (using.contains(path)) _CodeBody(path, code, 'functions', _freeFunctions(code)),
      ])
        if (c.openTaskUses(const {}, carriers, opener) case final uses when uses.isNotEmpty)
          '${c.path} ${c.name}': uses,
  };
}
