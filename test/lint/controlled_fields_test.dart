// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4538 -- a field whose value comes from a declared reference (a country, a currency, a time zone, a locale or
// language, a VAT rate, a unit, a category, a legal form) is picked from that reference, never typed. One registry
// names each controlled field and its reference; a field of the registry built as free text fails, whether written
// as a text field or through a helper that forwards its key to one.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The controlled fields: what a field's identity says it names, and the reference it is picked from.
final controlledFields = <String, ({RegExp identity, String reference})>{
  'country': (
    identity: _last('country'),
    reference: 'CountryField (the country catalogue)',
  ),
  'currency': (
    identity: _last('currency'),
    reference: 'CurrencyField (Currencies.selectable)',
  ),
  'time zone': (
    identity: _last('time_?zone|timezone'),
    reference: 'the time zone list',
  ),
  'locale': (
    identity: _last('locale|language'),
    reference: 'the format locales',
  ),
  'VAT rate': (
    identity: _last('(vat|tax)[-_]?rate'),
    reference: 'the VAT rates',
  ),
  'unit': (identity: _last('unit'), reference: 'the business\'s units'),
  'category': (
    identity: _last('category'),
    reference: 'the business\'s categories',
  ),
  'legal form': (
    identity: _last('legal[-_]?form'),
    reference: 'the country\'s legal forms',
  ),
};

/// An identity whose LAST word is one of [names] holds that value; one that goes on (`unit-price`,
/// `category-name`, `vat-rate-percent`) is an attribute of it, or the editor of the reference itself.
RegExp _last(String names) =>
    RegExp('(^|[-_.])($names)\$', caseSensitive: false);

/// [id] without its interpolated parts (`stock-unit-\$i` -> `stock-unit`).
String _plain(String id) => id.replaceAll(RegExp(r'[-_.]?\$\{?\w+\}?'), '');

/// Free-text fields of the registry that are allowed, each with why (the issue that removes it, or the reason it stays) and the count.
const _counted = <String, ({String why, int count})>{};

final _widget = RegExp(r'\b(?:AppTextField|TextFormField|TextField)\(');
final _identity = RegExp(
  r'''(?:ValueKey|Key)(?:<String>)?\('([^']+)'\)|fieldKey:\s*'([^']+)'|fields?\['([^']+)'\]''',
);

/// The controlled field [id] names, if any.
String? controlledBy(String id) {
  for (final e in controlledFields.entries) {
    if (e.value.identity.hasMatch(_plain(id))) return e.key;
  }
  return null;
}

/// The text of the call whose `(` is at [open].
String _callText(String text, int open) {
  var depth = 0;
  var end = open;
  for (; end < text.length; end++) {
    if (text[end] == '(') depth++;
    if (text[end] == ')' && --depth == 0) break;
  }
  return text.substring(open, end);
}

/// The helpers of [text] that build a text field from a key they are given: a function or constructor with a String
/// parameter that ends up in the text field's key.
Set<String> textFieldHelpers(String text) {
  final out = <String>{};
  final decl = RegExp(
    r'(?:^|\s)(_?[A-Za-z]\w*)\(\s*\{?[^()]*?\bString\??\s+(\w+)[^()]*\)\s*(?:=>|\{|:)',
  );
  for (final m in decl.allMatches(text)) {
    final name = m.group(1)!;
    if (const {'if', 'for', 'while', 'switch', 'catch'}.contains(name)) {
      continue;
    }
    final param = m.group(2)!;
    final body = text.substring(m.end, (m.end + 1500).clamp(0, text.length));
    final field = _widget.firstMatch(body);
    if (field == null) continue;
    final call = _callText(body, field.end - 1);
    final forwards = RegExp(
      '(?:ValueKey|Key)(?:<String>)?\\((?:\'[^\']*\\\$\\{?$param\\b[^\']*\'|$param)\\)|fieldKey:\\s*$param\\b',
    ).hasMatch(call);
    if (forwards) out.add(name);
  }
  return out;
}

/// The text-field helpers a call in [text] can reach: the PUBLIC helpers of the whole tree ([publicHelpers]), and the
/// private ones (`_name`) of [text] itself only. A private helper is callable in its own file alone, so another file's
/// `_text` that builds a text field says nothing about this file's `_text`.
Set<String> helpersFor(String text, Set<String> publicHelpers) => {
  ...publicHelpers,
  ...textFieldHelpers(text).where((name) => name.startsWith('_')),
};

/// The free-text controlled fields of the Dart file [path] holding [text]; [helpers] are the text-field helpers of
/// the whole tree.
List<String> scanDart(String path, String text, Set<String> helpers) {
  final found = <String>[];
  void check(String call, Iterable<String> ids) {
    // a field that only opens a lookup, or holds a number, is not a typed reference value
    if (call.contains('readOnly: true') ||
        call.contains('TextInputType.number')) {
      return;
    }
    for (final id in ids) {
      if (id.endsWith('-search')) continue;
      final kind = controlledBy(id);
      if (kind != null) {
        found.add("$path: '$id' ($kind)");
        return;
      }
    }
  }

  for (final m in _widget.allMatches(text)) {
    final call = _callText(text, m.end - 1);
    check(call, [
      for (final i in _identity.allMatches(call))
        i.group(1) ?? i.group(2) ?? i.group(3)!,
    ]);
  }
  if (helpers.isNotEmpty) {
    final calls = RegExp('\\b(${helpers.map(RegExp.escape).join('|')})\\(');
    for (final m in calls.allMatches(text)) {
      final call = _callText(text, m.end - 1);
      final first = RegExp(r"^\(\s*(?:\w+,\s*)*'([^'$]+)'").firstMatch(call);
      check(call, [
        if (first != null) first.group(1)!,
        for (final i in _identity.allMatches(call))
          i.group(1) ?? i.group(2) ?? i.group(3)!,
      ]);
    }
  }
  return found;
}

void main() {
  group('the scanner', () {
    test('a text field keyed by a controlled identity is found; a lookup, a search box and a read-only opener are not', () {
      expect(
        scanDart(
          'a.dart',
          "AppTextField(key: const ValueKey('item-unit'), label: x)",
          {},
        ),
        hasLength(1),
      );
      expect(
        scanDart('a.dart', "TextFormField(fieldKey: 'vat_rate')", {}),
        hasLength(1),
      );
      expect(
        scanDart('a.dart', "TextField(key: ValueKey('legal-form'))", {}),
        hasLength(1),
      );
      expect(
        scanDart('a.dart', "CurrencyField(fieldKey: 'currency')", {}),
        isEmpty,
      );
      expect(
        scanDart('a.dart', "TextField(key: ValueKey('country-search'))", {}),
        isEmpty,
      );
      expect(
        scanDart(
          'a.dart',
          "TextField(key: ValueKey('category'), readOnly: true)",
          {},
        ),
        isEmpty,
      );
      expect(
        scanDart('a.dart', "TextField(key: ValueKey('unit-price'))", {}),
        isEmpty,
        reason: 'an amount',
      );
    });

    test('a helper that forwards its key to a text field is found, and so is a call of it with a controlled key', () {
      const helper = '''
Widget _text(String id, TextEditingController c) => AppTextField(key: ValueKey('form-\$id'), controller: c);
''';
      final helpers = textFieldHelpers(helper);
      expect(helpers, {'_text'});
      expect(scanDart('a.dart', "_text('category', c)", helpers), hasLength(1));
      expect(scanDart('a.dart', "_text('name', c)", helpers), isEmpty);
    });

    test('a private helper counts in its own file only: a picker _text here and a text _text elsewhere give nothing', () {
      const picker = '''
Widget _text(String k, TextEditingController c) => CurrencyField(key: ValueKey('tax-\$k'), controller: c);
Widget build() => _text('currency', c);
''';
      const elsewhere = '''
Widget _text(String id, TextEditingController c) => AppTextField(key: ValueKey('form-\$id'), controller: c);
''';
      final public = {
        for (final source in [picker, elsewhere])
          ...textFieldHelpers(source).where((name) => !name.startsWith('_')),
      };
      expect(scanDart('a.dart', picker, helpersFor(picker, public)), isEmpty);
      // reverted: the text helper's own file still finds its controlled call
      const own = '''
$elsewhere
Widget build() => _text('currency', c);
''';
      expect(scanDart('b.dart', own, helpersFor(own, public)), hasLength(1));
    });

    test('a public helper reaches every file', () {
      const helper = '''
Widget codeText(String id, TextEditingController c) => AppTextField(key: ValueKey('form-\$id'), controller: c);
''';
      final public = textFieldHelpers(helper);
      expect(public, {'codeText'});
      expect(scanDart('c.dart', "codeText('country', c)", helpersFor('', public)), hasLength(1));
    });
  });

  test('no controlled field is free text in lib; the counted ones only fall', () {
    final dart = handWrittenDartFiles('lib').toList();
    final public = {
      for (final f in dart)
        ...textFieldHelpers(f.readAsStringSync()).where((name) => !name.startsWith('_')),
    };
    final found = [
      for (final f in dart)
        ...scanDart(
          f.path.replaceAll('\\', '/'),
          f.readAsStringSync(),
          helpersFor(f.readAsStringSync(), public),
        ),
    ];
    final counts = <String, int>{};
    for (final f in found) {
      final key = f.replaceFirst(RegExp(r' \(.*\)$'), '');
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final over = [
      for (final e in counts.entries)
        if (e.value > (_counted[e.key]?.count ?? 0)) '${e.key}: ${e.value}',
    ];
    final fallen = [
      for (final e in _counted.entries)
        if ((counts[e.key] ?? 0) < e.value.count)
          '${e.key}: ${counts[e.key] ?? 0} < ${e.value.count} (${e.value.why})',
    ];
    expect(
      over,
      isEmpty,
      reason:
          'a controlled field is picked from its reference (controlledFields)',
    );
    expect(
      fallen,
      isEmpty,
      reason: 'a counted exception fell: lower or remove its entry',
    );
  });
}
