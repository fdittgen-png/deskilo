// SPDX-License-Identifier: AGPL-3.0-or-later
//
// provider_hash.dart BASE [--write]: gives a provider whose body alone changed since BASE its new hash, without the
// generator. The generator writes from a declaration its annotation, its doc comment, its types and its parameters; the
// body shows only in the hash. Whatever else changed is named, and needs build_runner.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:crypto/crypto.dart';

final _className = RegExp(r'\bclass\s+(\w+)');

/// One provider of a source file: its hash, everything else the generator writes from it, and its doc comment, which the
/// hash leaves out.
typedef Declared = ({String hash, String shape, String doc});

/// The name the generator derives a provider's hash function from.
String? nameOf(Declaration d) => switch (d) {
  FunctionDeclaration() => d.name.lexeme,
  ClassDeclaration() => switch (_className.firstMatch(d.toSource())?[1]) {
    final String n => n[0].toLowerCase() + n.substring(1),
    null => null,
  },
  _ => null,
};

/// The doc comment of a declaration as it stands in the source.
String docOf(Declaration d) => d.documentationComment?.tokens.map((t) => t.lexeme).join('\n') ?? '';

/// What the generator reads of a declaration beside its body.
String shapeOf(Declaration d) {
  final notes = d.metadata.map((m) => m.toSource()).join('\n');
  final head = switch (d) {
    FunctionDeclaration() =>
      '${d.returnType?.toSource()} ${d.name.lexeme}${d.functionExpression.typeParameters?.toSource() ?? ''}'
          '${d.functionExpression.parameters?.toSource() ?? ''}',
    ClassDeclaration() => () {
      final text = d.toSource();
      final builds = [
        for (final m in d.childEntities.whereType<AstNode>().expand(_methods))
          if (m.name.lexeme == 'build')
            '${m.metadata.map((a) => a.toSource()).join(' ')} ${m.returnType?.toSource()} build${m.parameters?.toSource() ?? ''}',
      ];
      return '${text.substring(0, text.indexOf('{'))} | ${builds.join(' | ')}';
    }(),
    _ => d.toSource(),
  };
  return '${docOf(d)}\n$notes\n$head';
}

/// The methods of a class, wherever this version of the analyzer keeps them.
Iterable<MethodDeclaration> _methods(AstNode node) sync* {
  if (node is MethodDeclaration) {
    yield node;
  } else if (node is! Expression && node is! Statement) {
    for (final child in node.childEntities.whereType<AstNode>()) {
      yield* _methods(child);
    }
  }
}

/// The providers a source text declares, by name.
Map<String, Declared> providersIn(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  return {
    for (final d in unit.declarations)
      if (d.metadata.any((a) => a.name.name == 'riverpod' || a.name.name == 'Riverpod'))
        if (nameOf(d) case final String name)
          name: (hash: sha1.convert(utf8.encode(d.toSource())).toString(), shape: shapeOf(d), doc: docOf(d)),
  };
}

/// The outcome for one generated file: its new text, and the providers that need the generator.
({String text, List<String> set, List<String> left}) renew(String before, String now, String generated) {
  final old = providersIn(before), present = providersIn(now);
  var text = generated;
  final set = <String>[], left = <String>[];
  for (final MapEntry(key: name, value: p) in present.entries) {
    final line = RegExp("String _\\\$${name}Hash\\(\\)\\s*=>\\s*r?'([0-9a-f]{40})';").firstMatch(text);
    final was = old[name];
    if (line?[1] == p.hash) {
      // The hash does not know the doc comment, the generated file repeats it.
      if (was != null && was.doc != p.doc && !p.doc.split('\n').every(text.contains)) left.add(name);
      continue;
    }
    // The block on disk has to be the one the generator made for the old declaration, or something else is stale too.
    if (line == null || was == null || was.shape != p.shape || line[1] != was.hash) {
      left.add(name);
      continue;
    }
    text = text.replaceRange(line.start, line.end, line[0]!.replaceFirst(line[1]!, p.hash));
    set.add(name);
  }
  // A provider that is gone leaves its block behind, which only the generator takes out.
  left.addAll(old.keys.where((n) => !present.containsKey(n) && text.contains('_\$${n}Hash()')));
  return (text: text, set: set, left: left);
}

/// The text of a file at a commit, or null.
String? at(String commit, String path) {
  final r = Process.runSync('git', ['show', '$commit:$path'], stdoutEncoding: utf8);
  return r.exitCode == 0 ? r.stdout as String : null;
}

void main(List<String> args) {
  final base = args.first, write = args.contains('--write');
  if (args.contains('--history')) return _history(base, args[args.indexOf('--history') + 1]);
  final changed = Process.runSync('git', ['diff', '--name-only', '--diff-filter=AM', base, '--', 'lib', 'packages']).stdout as String;
  var code = 0;
  for (final path in changed.split('\n').where((p) => p.endsWith('.dart') && !p.endsWith('.g.dart'))) {
    final made = File('${path.substring(0, path.length - 5)}.g.dart');
    if (!made.existsSync()) continue;
    final r = renew(at(base, path) ?? '', File(path).readAsStringSync(), made.readAsStringSync());
    for (final n in r.set) {
      stdout.writeln('${write ? 'set' : 'stale'}: ${made.path}: $n');
    }
    for (final n in r.left) {
      stdout.writeln('needs build_runner: ${made.path}: $n');
      code = 1;
    }
    if (write && r.set.isNotEmpty) made.writeAsStringSync(r.text);
  }
  exitCode = code;
}

/// The dry run over the past: every generated file two neighbouring commits changed, made again and compared.
void _history(String from, String to) {
  final commits = (Process.runSync('git', ['log', '--first-parent', '--format=%H', '$from..$to']).stdout as String).trim().split('\n');
  var same = 0, other = 0, needs = 0, only = 0;
  for (final c in commits) {
    final files = (Process.runSync('git', ['diff', '--name-only', '--diff-filter=M', '$c^1', c, '--', 'lib', 'packages']).stdout as String)
        .split('\n').where((p) => p.endsWith('.g.dart'));
    for (final g in files) {
      final path = '${g.substring(0, g.length - 7)}.dart';
      final before = at('$c^1', path), now = at(c, path), was = at('$c^1', g), made = at(c, g);
      if (before == null || now == null || was == null || made == null || !made.contains('Hash() =>')) continue;
      final r = renew(before, now, was);
      if (r.left.isNotEmpty) {
        needs++;
        continue;
      }
      if (r.set.isEmpty && was == made) continue;
      if (r.text == made) {
        same++;
        if (r.set.isNotEmpty) only++;
      } else {
        other++;
        stdout.writeln('DIFFERS: ${c.substring(0, 10)} $g (set ${r.set})');
      }
    }
  }
  stdout.writeln('commits ${commits.length}: made the same $same (with a hash set $only), different $other, needs build_runner $needs');
}
