// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which providers of the app follow the business that is open, read from the
// source: the guard of a change of business and the count of raw values in
// the pages both start from this list, so a new provider is on it at once.
import 'dart:io';

/// The two providers that say which business is open.
const businessRoots = {'activeWorkspaceIdProvider', 'currentWorkspaceProvider'};

/// The one way a provider asks for the id alone; a call of it is a dependency
/// on the business like a watch of the business itself.
const _idHelper = 'currentWorkspaceId';

/// One provider as its source declares it.
class DeclaredProvider {
  /// A provider [name] of [file], [kept] alive or not, answering later
  /// ([async]) or at once, which reads [reads].
  const DeclaredProvider({
    required this.name,
    required this.file,
    required this.kept,
    required this.async,
    required this.reads,
  });

  /// Its name, as a page writes it: servicesProvider.
  final String name;

  /// The file that declares it.
  final String file;

  /// Whether it lives on while nothing shows it.
  final bool kept;

  /// Whether its answer is an AsyncValue: only such a one can hold the answer
  /// of before while it reads again.
  final bool async;

  /// The providers and the ref helpers it watches or listens to.
  final Set<String> reads;
}

/// Every provider under [root] that follows the open business, directly or
/// through another provider, by name. The demonstration is left out: it
/// replaces repositories, never what the app reads from them.
Map<String, DeclaredProvider> businessProviders({String root = 'lib'}) {
  final sources = <String, String>{
    for (final f in Directory(root).listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.contains('/core/demo/'))
        f.path: _withoutComments(f.readAsStringSync()),
  };
  return followersOf(sources);
}

/// The providers of [sources] (path to text) that follow the business.
Map<String, DeclaredProvider> followersOf(Map<String, String> sources) {
  final providers = <String, DeclaredProvider>{};
  final helpers = <String, Set<String>>{};
  sources.forEach((path, text) {
    for (final p in _annotated(path, text).followedBy(_written(path, text))) {
      providers[p.name] = p;
    }
    helpers.addAll(_refHelpers(path, text));
  });

  final follows = {...businessRoots, _idHelper};
  // Until nothing is added: a provider may follow through several others.
  for (var before = -1; before != follows.length;) {
    before = follows.length;
    for (final p in providers.values) {
      if (p.reads.any((r) => _follows(follows, r, p.file))) follows.add(p.name);
    }
    helpers.forEach((name, reads) {
      final file = name.split('#').first;
      if (reads.any((r) => _follows(follows, r, file))) follows.add(name);
    });
  }
  return {
    for (final p in providers.values)
      if (follows.contains(p.name)) p.name: p,
  };
}

/// Whether [read], as written in [file], is among [follows]: a private helper
/// is known by its file, everything else by its name.
bool _follows(Set<String> follows, String read, String file) =>
    follows.contains(read) || follows.contains('$file#$read');

/// [text] with its comments blanked, so prose never counts as code.
String _withoutComments(String text) =>
    text.replaceAll(RegExp(r'^\s*//.*$|\s//[^\n]*', multiLine: true), '');

/// The providers and helpers a [body] watches or listens to.
Set<String> _readsOf(String body) => {
  for (final m in RegExp(
    r'(?:watch|listen)(?:<[^(]*>)?\(\s*(\w+Provider)\b',
  ).allMatches(body))
    m.group(1)!,
  for (final m in RegExp(r'\b(\w+)\(\s*ref\b').allMatches(body)) m.group(1)!,
};

/// The providers the generator makes from an annotation.
Iterable<DeclaredProvider> _annotated(String path, String text) sync* {
  final start = RegExp(
    r'^@(riverpod\b|Riverpod\((?<args>[^)]*)\))\s*(?:@\w+(?:\([^)]*\))?\s*)*',
    multiLine: true,
  );
  for (final m in start.allMatches(text)) {
    final head = text.substring(m.end);
    final body = _declaration(head);
    final notifier = RegExp(r'^class (\w+) extends').firstMatch(head);
    final String name;
    final bool async;
    if (notifier != null) {
      name = notifier.group(1)!;
      async = RegExp(r'\b(Future|FutureOr|Stream)<[^;{]*\bbuild\(').hasMatch(body);
    } else {
      final function = RegExp(r'^(?<type>[\s\S]*?)\b(?<name>\w+)\(\s*Ref\b').firstMatch(head);
      if (function == null) continue;
      name = function.namedGroup('name')!;
      async = RegExp(r'^(Future|FutureOr|Stream)<').hasMatch(function.namedGroup('type')!);
    }
    yield DeclaredProvider(
      name: '${name[0].toLowerCase()}${name.substring(1).replaceFirst(RegExp(r'Notifier$'), '')}Provider',
      file: path,
      kept: (m.namedGroup('args') ?? '').contains('keepAlive: true'),
      async: async,
      reads: _readsOf(body),
    );
  }
}

/// The providers written out by hand.
Iterable<DeclaredProvider> _written(String path, String text) sync* {
  final start = RegExp(
    r'^final (?:[\w<>,?. ({})\[\]]+ )?(?<name>\w+Provider)\s*=\s*(?<kind>(?:Async|Stream|Future|State|Notifier)*Provider)\b(?<mods>[.\w]*)',
    multiLine: true,
  );
  for (final m in start.allMatches(text)) {
    yield DeclaredProvider(
      name: m.namedGroup('name')!,
      file: path,
      kept: !m.namedGroup('mods')!.contains('autoDispose'),
      async: RegExp('Async|Stream|Future').hasMatch(m.namedGroup('kind')!),
      reads: _readsOf(_declaration(text.substring(m.start))),
    );
  }
}

/// What the top-level functions that are handed a Ref read, by file and name.
Map<String, Set<String>> _refHelpers(String path, String text) => {
  for (final m in RegExp(
    r'^[A-Z(][^\n;={]*?\b(\w+)(?:<[^(]*>)?\(\s*(?:Widget)?Ref ref\b',
    multiLine: true,
  ).allMatches(text))
    '$path#${m.group(1)}': _readsOf(_declaration(text.substring(m.start))),
};

/// The first declaration of [text]: up to the end of its body, or to the
/// semicolon that closes it.
String _declaration(String text) {
  var depth = 0;
  for (var i = 0; i < text.length; i++) {
    switch (text[i]) {
      case '(' || '[' || '{':
        depth++;
      case ')' || ']':
        depth--;
      case '}':
        if (--depth == 0 && !_goesOn(text, i + 1)) return text.substring(0, i + 1);
      case ';' when depth == 0:
        return text.substring(0, i + 1);
    }
  }
  return text;
}

/// Whether the declaration goes on after the brace before [at]: a record type
/// or a set in an expression is followed by more of it, a body by a new line.
bool _goesOn(String text, int at) => at < text.length && text[at] != '\n';
