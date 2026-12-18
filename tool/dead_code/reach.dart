// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5161 — the reach scan, the dead-code scan's third mode: every file of
// `lib/` that no walk of imports, exports and parts from `lib/main.dart`
// reaches. The first two modes match names, so a file whose declarations
// are private (a page made private and so left behind), or whose only
// mention is a string in a test, escapes them; a file the app never
// imports is dead whatever it declares.
//
// Every target of a directive is followed, a conditional import's
// alternatives (`if (dart.library.io) '…'`) included: the walk does not
// know the platform. `package:<this package>/…` and relative URIs are
// followed inside `lib/`; `dart:` and other packages are not. Comments are
// blanked first, so a directive in a comment is not one.
part of 'scan.dart';

/// The files of `lib/` under [root] that nothing reached from [entry]
/// imports, exports or holds as a part, sorted. Generated parts are reached
/// through their library like any part.
List<String> scanUnreachedFiles(String root, {String entry = 'lib/main.dart'}) {
  final package = _packageName(root);
  final all = <String>{
    for (final f in Directory('$root/lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        f.path.substring(root.length + 1).replaceAll(r'\', '/'),
  };
  final reached = <String>{};
  final pending = [entry];
  while (pending.isNotEmpty) {
    final path = pending.removeLast();
    if (!all.contains(path) || !reached.add(path)) continue;
    final text = File('$root/$path').readAsStringSync();
    for (final uri in directiveUris(text)) {
      final target = _resolve(uri, path, package);
      if (target != null) pending.add(target);
    }
  }
  return (all.difference(reached).toList()..sort());
}

final _directive = RegExp(
  r'^[ \t]*(import|export|part)\b(?![ \t]+of\b)([^;]*);',
  multiLine: true,
);
final _quoted = RegExp(r'''(['"])(.*?)\1''');

/// Every URI the `import`, `export` and `part` directives of [text] name,
/// the alternatives of a conditional import included; `part of` is not a
/// target.
List<String> directiveUris(String text) => [
  for (final d in _directive.allMatches(_lex(text).withStrings))
    for (final q in _quoted.allMatches(d.group(2)!)) q.group(2)!,
];

/// [uri] as a path under `lib/`, seen from [from]; null outside it.
String? _resolve(String uri, String from, String package) {
  if (uri.startsWith('package:$package/')) {
    return 'lib/${uri.substring('package:$package/'.length)}';
  }
  if (uri.contains(':')) return null;
  final parts = from.split('/')..removeLast();
  for (final segment in uri.split('/')) {
    if (segment == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (segment != '.' && segment.isNotEmpty) {
      parts.add(segment);
    }
  }
  final path = parts.join('/');
  return path.startsWith('lib/') ? path : null;
}

/// The `name:` of [root]'s pubspec.
String _packageName(String root) {
  final pubspec = File('$root/pubspec.yaml');
  if (!pubspec.existsSync()) return '';
  final m = RegExp(
    r'^name:\s*(\S+)',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync());
  return m?.group(1) ?? '';
}
