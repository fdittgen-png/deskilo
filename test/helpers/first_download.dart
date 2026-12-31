// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which files a browser fetches at once when it starts a file of this repository: what it imports, exports and is made
// of, and theirs, but not what stands behind a `deferred as`.
import 'dart:io' show File;

/// The imports, exports and parts of a file.
final _directive = RegExp(r'''^(?:import|export|part)\s+(?!of\b)([^;]*);''', multiLine: true);

final _own = RegExp(r'^package:(deskilo\w*)/(.*)$');

/// The file [uri] names in [from], or null for one outside this repository.
String? _fileOf(String from, String uri) {
  final own = _own.firstMatch(uri);
  if (own != null) return '${own[1] == 'deskilo' ? '' : 'packages/${own[1]}/'}lib/${own[2]}';
  if (uri.contains(':')) return null;
  return Uri.parse(from).resolve(uri).path;
}

/// Every file reached from [start] with the first download, each with the file that led to it.
Map<String, String?> firstDownload(String start) {
  final cameFrom = <String, String?>{start: null};
  final open = [start];
  while (open.isNotEmpty) {
    final path = open.removeLast();
    final file = File(path);
    if (!file.existsSync()) continue;
    for (final directive in _directive.allMatches(file.readAsStringSync())) {
      final words = directive.group(1)!;
      if (words.contains(' deferred as ')) continue;
      // Every branch of a conditional import counts: one of them is the web's.
      for (final uri in RegExp("'([^']+)'").allMatches(words)) {
        final next = _fileOf(path, uri.group(1)!);
        if (next == null || cameFrom.containsKey(next)) continue;
        cameFrom[next] = path;
        open.add(next);
      }
    }
  }
  return cameFrom;
}

/// The way from the start to [path], one file under the other.
String wayTo(Map<String, String?> cameFrom, String path) {
  final way = <String>[];
  for (String? at = path; at != null; at = cameFrom[at]) {
    way.insert(0, at);
  }
  return way.join('\n    -> ');
}
