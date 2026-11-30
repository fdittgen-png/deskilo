// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4538 -- a field whose value comes from a declared reference (a country, a currency, a time zone, a locale or
// language, a VAT rate, a unit, a category, a legal form) is picked from that reference, never typed. One registry
// names each controlled field and its reference; a field of the registry built as free text fails, whether written
// as a text field, through a helper that forwards its key to one, or as a 'text' answer of the setup page; the setup
// page's currency list is the app's.
import 'dart:io';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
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

/// Free-text fields of the registry that are allowed for now, each with the issue that removes it and the count.
const _counted = <String, ({String issue, int count})>{
  "web/setup_params.js: 'mentions.legalForm'": (issue: '#4535', count: 1),
  "lib/features/money/presentation/widgets/legal_identity_sections.dart: 'legal-identity-legal-form'":
      (issue: '#4535', count: 1),
  "lib/features/money/presentation/widgets/setup_legal_identity_step.dart: 'setup-legal-form'":
      (issue: '#4535', count: 1),
  "lib/features/workspace/presentation/widgets/cost_allocation_editor.dart: 'allocation-category'":
      (issue: '#4551', count: 1),
};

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

/// The free-text controlled answers of a setup page script [text] at [path]: `['path','label','text'`.
List<String> scanSetupJs(String path, String text) => [
  for (final m in RegExp(r"\['([\w.]+)','\w+','text'").allMatches(text))
    if (controlledBy(m.group(1)!.split('.').last) case final kind?)
      "$path: '${m.group(1)}' ($kind)",
];

/// The codes of the setup page's `const CURRENCIES=[…]` in [text].
List<String> setupCurrencies(String text) {
  final list = RegExp(r'const CURRENCIES=\[([^\]]*)\]').firstMatch(text);
  return [
    for (final m in RegExp("'([A-Z]{3})'").allMatches(list?.group(1) ?? ''))
      m.group(1)!,
  ];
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

    test('a text answer of the setup page with a controlled path is found; an enum is not', () {
      expect(
        scanSetupJs(
          's.js',
          "['mentions.legalForm','mentionLegalForm','text'],",
        ),
        hasLength(1),
      );
      expect(
        scanSetupJs(
          's.js',
          "['currency','identityCurrency','enum',()=>CURRENCIES.slice()],",
        ),
        isEmpty,
      );
      expect(scanSetupJs('s.js', "['city','fieldCity','text'],"), isEmpty);
    });

    test('the setup currencies are read from the page', () {
      expect(setupCurrencies("const CURRENCIES=['CHF','EUR'];"), [
        'CHF',
        'EUR',
      ]);
    });
  });

  test('no controlled field is free text, in lib or on the setup page; the counted ones only fall', () {
    final dart = handWrittenDartFiles('lib').toList();
    final helpers = {
      for (final f in dart) ...textFieldHelpers(f.readAsStringSync()),
    };
    final found = [
      for (final f in dart)
        ...scanDart(
          f.path.replaceAll('\\', '/'),
          f.readAsStringSync(),
          helpers,
        ),
      for (final f in Directory('web').listSync().whereType<File>())
        if (RegExp(r'setup\w*\.js$').hasMatch(f.path))
          ...scanSetupJs(
            'web/${f.uri.pathSegments.last}',
            f.readAsStringSync(),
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
          '${e.key}: ${counts[e.key] ?? 0} < ${e.value.count} (${e.value.issue})',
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

  test('the setup page offers the currencies the app can select', () {
    final page = setupCurrencies(
      File('web/setup_params.js').readAsStringSync(),
    );
    expect(page.toSet(), Currencies.selectable.toSet());
  });
}
