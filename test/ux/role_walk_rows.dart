// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a walk knows which row of the surface manifest it opened, and how the forms write an amount.
import 'dart:convert';
import 'dart:io';

/// The surfaces of the manifest, by key.
final Map<String, Map<String, Object?>> manifestRows = {
  for (final r in (jsonDecode(File('test/fixtures/surface_manifest.json').readAsStringSync()) as Map)['surfaces'] as List)
    (r as Map)['key'] as String: r.cast<String, Object?>(),
};

/// One frame of the app in a printed call stack: the member and the file.
final _frame = RegExp(r'^#\d+\s+(?:new )?(.+?) \(package:deskilo/(.+?):\d+');

/// The rows of the launch site nearest to the opened window in [stack]: the member the call was made in and the launcher
/// it called. Where one member has several such rows, the widget the window [built] tells them apart; a row may also
/// name a class that is no widget, so that name alone never refuses a row.
Set<String> rowsOf(String stack, Set<String> built) {
  final called = <String>{};
  for (final line in stack.split('\n')) {
    final m = _frame.firstMatch(line);
    if (m == null) continue;
    final file = 'lib/${m[2]}';
    final member = m[1]!.replaceAll('.<anonymous closure>', '').split('|').last;
    final rows = {
      for (final MapEntry(:key, :value) in manifestRows.entries)
        if (value['file'] == file &&
            !value.containsKey('excluded') &&
            _sameMember(value['where']! as String, member) &&
            called.contains((value['launcher']! as String).split('.').last))
          key,
    };
    if (rows.length == 1) return rows;
    if (rows.isNotEmpty) return {for (final r in rows) if (built.contains(manifestRows[r]!['builds'])) r};
    called.add(member.split('.').last);
  }
  return const {};
}

/// Whether the running [member] is the declaration [where] of the manifest, or a local function inside it. A member of an
/// extension runs under another class name, so its own name is enough within one file.
bool _sameMember(String where, String member) =>
    member == where || member.startsWith('$where.') || member.split('.').last == where.split('.').last;

/// An amount in minor units as a form shows it.
String amount(int minor) => (minor / 100).toStringAsFixed(2);

/// An amount in minor units as an editable field holds it: without cents when there are none.
String typed(int minor) => minor % 100 == 0 ? '${minor ~/ 100}' : amount(minor);

/// An amount in minor units as a line of text shows it in English, its thousands apart.
String grouped(int minor) => amount(minor).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+\.)'), (m) => '${m[1]},');
