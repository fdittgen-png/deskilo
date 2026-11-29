// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4407 -- a business kind is a `KnownBusinessKind` (lib/features/workspace/domain/known_business_kind.dart): a screen asks
// `KnownBusinessKind.fromCode(code)` and switches on the enum, so the compiler sees every kind and an unknown code reads as
// null. Comparing a kind's code by hand is refused under lib/features, at a ceiling of 0:
//   * the codes only a business kind has (coworking, studio, practice, salon, freelancer) in a comparison, a switch arm
//     or a `contains`;
//   * `shop` and `service`, which other things are called too (a sale's kind, an invoice line's category), when they are
//     compared to a kind (`kind == 'shop'`, `kinds.contains('shop')`) or looked for with `contains('shop')`;
//   * `kinds.first ==` and a profile read by hand (`profile['...']`).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _enumFile = 'lib/features/workspace/domain/known_business_kind.dart';

final _onlyKinds = RegExp(
  r"(?:==|!=)\s*'(?:coworking|studio|practice|salon|freelancer)'|case\s+'(?:coworking|studio|practice|salon|freelancer)'"
  r"|'(?:coworking|studio|practice|salon|freelancer)'\s*(?:=>|\|\|)|contains\(\s*'(?:coworking|studio|practice|salon|freelancer)'\s*\)",
);
final _sharedWords = RegExp(
  r"kinds?\w*\s*(?:==|!=)\s*'(?:shop|service)'|kinds?\w*\s*\.\s*contains\(\s*'(?:shop|service)'\s*\)|contains\(\s*'shop'\s*\)",
  caseSensitive: false,
);
final _byHand = RegExp(r"kinds\s*\.\s*first\s*==|profile\['");

/// `path:line: text` for each hand comparison of a business kind in [sources] (path -> text); comments are not read.
List<String> kindLiterals(Map<String, String> sources) {
  final found = <String>[];
  for (final MapEntry(key: path, value: text) in sources.entries) {
    if (path == _enumFile) continue;
    final lines = text.split('\n');
    for (final (i, line) in lines.indexed) {
      final code = line.replaceFirst(RegExp(r'//.*$'), '');
      if (_onlyKinds.hasMatch(code) ||
          _sharedWords.hasMatch(code) ||
          _byHand.hasMatch(code)) {
        found.add('$path:${i + 1}: ${line.trim()}');
      }
    }
  }
  return found..sort();
}

void main() {
  test('no business kind is compared by hand under lib/features: the ceiling is 0', () {
    final sources = {
      for (final f in Directory(
        'lib/features',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
          f.path: f.readAsStringSync(),
    };
    final found = kindLiterals(sources);
    expect(
      found,
      isEmpty,
      reason:
          'Ask KnownBusinessKind.fromCode(code) and switch on the enum ($_enumFile):\n  ${found.join('\n  ')}',
    );
  });

  test('the lint can fail: the hand comparisons are found; a sale kind, an invoice category and a comment are not', () {
    const old = '''
bool get isShop => kind == 'shop' || more.contains('shop');
final coworking = workspace.kinds.isEmpty || workspace.kinds.first == 'coworking';
String? label(String code) => switch (code) { 'salon' => 'Salon', _ => null };
final on = profile['placeBooking'] == false;''';
    const fine = '''
String saleKind(String kind) => switch (kind) { 'service' => 'Service', _ => '' };
String category(String c) => switch (c) { 'service' => 'Services', 'goods' => 'Goods', _ => '' };
// kind == 'shop' was the old way
final shop = KnownBusinessKind.fromCode(code)?.asksShopType ?? false;''';
    expect(kindLiterals({'lib/features/a.dart': old}), [
      "lib/features/a.dart:1: bool get isShop => kind == 'shop' || more.contains('shop');",
      "lib/features/a.dart:2: final coworking = workspace.kinds.isEmpty || workspace.kinds.first == 'coworking';",
      "lib/features/a.dart:3: String? label(String code) => switch (code) { 'salon' => 'Salon', _ => null };",
      "lib/features/a.dart:4: final on = profile['placeBooking'] == false;",
    ]);
    expect(
      kindLiterals({'lib/features/b.dart': fine, _enumFile: old}),
      isEmpty,
    );
  });
}
