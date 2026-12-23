// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a large window a record's own page draws nothing: its list draws the record beside itself. A plain push of a
// record's address from any other page therefore changes the address and leaves the old page on screen. No file of lib
// pushes one: openRecord (its list), openRecordFrom or openRecordOver (any other page) open it.
import 'dart:io';

import 'package:deskilo/core/navigation/record_addresses.dart';
import 'package:flutter_test/flutter_test.dart';

/// The one file that may push a record's address: it decides how a record opens.
const _opener = 'lib/core/navigation/list_detail_route.dart';

final _push = RegExp(r'\.push(?:<[^>(]*>)?\(\s*');
final _constant = RegExp(r"const (?:String )?(\w+)\s*=\s*'(/[^'$]*)'");
final _helper = RegExp(r"static String (\w+)\([^)]*\)\s*=>\s*'([^']*)'");

/// The addresses the names of [sources] stand for: `invoicesPath` a text, `invoice()` a text with its `$id`.
Map<String, String> _names(Iterable<String> sources) => {
  for (final s in sources) ...{
    for (final m in _constant.allMatches(s)) m[1]!: m[2]!,
    for (final m in _helper.allMatches(s)) '${m[1]!}()': m[2]!,
  },
};

/// The record address the call that starts [argument] pushes, with `*` for its id; null when it pushes none.
String? _recordPushed(String argument, Map<String, String> names) {
  final helper = RegExp(r'^Routes\.(\w+)\(').firstMatch(argument);
  final literal = RegExp(r"^'([^']*)'").firstMatch(argument);
  final address = switch ((helper, literal)) {
    (final h?, _) => names['${h[1]!}()'],
    (_, final l?) => l[1]!.replaceAllMapped(
      RegExp(r'\$(?:\{(?:Routes\.)?(\w+)\}|(\w+))'),
      (m) => names[m[1] ?? m[2]] ?? m[0]!,
    ),
    _ => null,
  };
  if (address == null) return null;
  final cut = address.indexOf(r'/$');
  if (cut < 0 || !recordLists.contains(address.substring(0, cut))) return null;
  // a page below the record (its edit form) or a query is not the record
  return RegExp(r'^/\$(\{.*\}|\w+)$').hasMatch(address.substring(cut)) ? '${address.substring(0, cut)}/*' : null;
}

/// Every push of a record's address in [source].
List<String> _recordPushes(String source, Map<String, String> names) => [
  for (final m in _push.allMatches(source)) ?_recordPushed(source.substring(m.end), names),
];

void main() {
  final files = {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart') && !f.path.contains('/l10n/')) f.path: f.readAsStringSync(),
  };
  final names = _names(files.values);

  test('the scan sees a record pushed by its helper, its constant or its address, and nothing else', () {
    expect(_recordPushes('context.push(Routes.invoice(id));', names), ['/invoices/*']);
    expect(_recordPushes(r"context.push<void>(  '$purchaseDocPath/${e.bill}',", names), ['/money/purchases/doc/*']);
    expect(_recordPushes(r"router.push('${Routes.moneyProjects}/$id')", names), ['/money/projects/*']);
    expect(_recordPushes("context.push(Routes.moneyQuoteEdit(id)); context.push('/invoices'); x.push(route);", names), isEmpty);
    expect(_recordPushes('context.push(Routes.member(id));', names), isEmpty);
  });

  test('every list a route draws a record beside is named', () {
    final routes = files.entries.where((f) => f.key.startsWith('lib/app/routes/'));
    final drawn = routes.fold(0, (n, f) => n + 'recordPage('.allMatches(f.value).length);
    expect(recordLists, hasLength(drawn), reason: 'add the list of the new record route to recordLists');
  });

  test('no page pushes the address of a record', () {
    expect([
      for (final f in files.entries)
        if (f.key != _opener)
          for (final a in _recordPushes(f.value, names)) '${f.key} pushes $a: use openRecordFrom or openRecordOver',
    ], isEmpty);
  });
}
