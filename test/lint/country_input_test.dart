// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person gives a country in one way only: the country lookup
// (`CountryField`), over the operating list for the business and its sites,
// the postal list for parties and addresses, and the installed filings for a
// VAT filing profile. The telephone prefix is the
// one exception, with its own field. Three rules hold that shape for every file
// under lib/:
//
// 1. Outside the two fields, no file builds a list of options from the
//    country catalogues: a dropdown or a lookup of its own over
//    `CountryCatalog.countries`, `CountryCatalog.addressCodes` or
//    `PostalGeography.countries` is a second country input that drifts from
//    the first (its own order, its own names, its own handling of a stored
//    value the list does not hold). A screen that lists the countries of
//    the installed VAT filings (`installedVatFilings`) is the same second
//    input, reading no catalogue at all.
// 2. A text controller whose name says it holds a country is handed to
//    `CountryField` (as its `controller`) or to `PhoneField` (as its
//    `country`): a controller that reaches any other widget is a free-text
//    country, or a lookup that is not the shared one.
//
// 3. The field is called "Country" everywhere: `CountryField` takes no label,
//    so a form that wants another name for it is refused here. Whose country
//    it is, where that needs saying, is its helper text.
//
// The rules count from zero: a new offender fails the test with its path.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The files that own the country inputs, and the catalogues they read.
const _owners = {
  'lib/core/ui/country_field.dart',
  'lib/core/ui/phone_field.dart',
};

/// Country controllers handed on through a helper of their own, with why.
/// Each entry must still name a controller the file declares.
const Map<String, String> _handedThroughHelper = {
  "lib/features/money/presentation/widgets/tax_reference_sheets.dart: fields['country']":
      'handed to taxReferenceCodeField, which shows CountryField unless the '
      "row holds the reference's any-country wildcard, kept as text",
};

/// The catalogue library itself defines its lists; it builds no input.
const _catalogueDir = 'lib/core/country/';

/// A list built from a catalogue: a loop over it, or a call that maps,
/// filters or expands it into options. Reading one entry (`first`,
/// `lookup`) or asking whether a code is listed (`any`, `isKnown`) builds
/// nothing and is not counted.
final _optionsFromCatalogue = RegExp(
  r'for\s*\(\s*(?:final|var)\s+\w+\s+in\s+(?:CountryCatalog|PostalGeography)\s*\.\s*(?:countries|addressCodes)\b'
  r'|(?:CountryCatalog|PostalGeography)\s*\.\s*countries\s*\.\s*(?:map|where|expand|toList|followedBy)\s*\('
  r'|CountryCatalog\s*\.\s*addressCodes\s*\(',
);

/// A list built from the installed VAT filings: a loop over them or a call
/// that maps, filters or expands them. Counted in presentation files only,
/// where a list is an input; the application layer reads the filings to
/// resolve, write and measure, which builds no option. Reading one entry
/// (`first`) builds nothing and is not counted.
final _optionsFromFilings = RegExp(
  r'for\s*\(\s*(?:final|var)\s+\w+\s+in\s+installedVatFilings\b'
  r'|installedVatFilings\s*\.\s*(?:map|where|expand|toList|followedBy)\s*\(',
);

/// Whether [path] holds widgets: the files where a list of countries is an
/// input.
bool _isPresentation(String path) => path.contains('/presentation/');

/// A text controller declared under a name that holds a country: a field or
/// a local (`_country = TextEditingController(`, `TextEditingController
/// _phoneCountry;`).
final _declaredController = RegExp(
  r'(\w*[cC]ountry\w*)\s*=\s*TextEditingController\s*\('
  r'|TextEditingController\??\s+(\w*[cC]ountry\w*)\s*[;=,)]',
);

/// A bag of controllers (`fields = FormControllers({...})`): its name, and
/// the text of the map, from which the keys naming a country are read.
final _controllerBag = RegExp(r'(\w+)\s*=\s*FormControllers\s*\(\s*\{');
final _countryKey = RegExp(r"'(\w*country\w*)'\s*:", caseSensitive: false);

/// [path] relative to the repository, with forward slashes.
String _relative(String path) =>
    path.replaceAll('\\', '/').replaceFirst(RegExp(r'^.*?(?=lib/)'), '');

/// [text] without its line comments, so a sentence about the catalogue is
/// not read as code.
String _code(String text) => text
    .split('\n')
    .map((l) => l.trimLeft().startsWith('//') ? '' : l)
    .join('\n');

/// The text of the call or literal whose opening bracket is at [open], up to
/// its matching closing bracket.
String _balanced(String text, int open) {
  final opening = text[open];
  final closing = switch (opening) {
    '(' => ')',
    '{' => '}',
    _ => ']',
  };
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == opening) depth++;
    if (text[i] == closing && --depth == 0) return text.substring(open, i + 1);
  }
  return text.substring(open);
}

/// The argument lists of every call of [widget] in [code].
Iterable<String> _calls(String code, String widget) sync* {
  for (final m in RegExp('\\b$widget\\s*\\(').allMatches(code)) {
    yield _balanced(code, m.end - 1);
  }
}

/// The country controllers [code] declares, each as the expression a widget
/// would be handed (`_country`, `fields['country']`).
Set<String> _countryControllers(String code) => {
  for (final m in _declaredController.allMatches(code))
    (m.group(1) ?? m.group(2))!,
  for (final bag in _controllerBag.allMatches(code))
    for (final key in _countryKey.allMatches(_balanced(code, bag.end - 1)))
      "${bag.group(1)}['${key.group(1)}']",
};

/// The expression a widget call hands [controller] under, as a pattern:
/// the controller itself, or the same name without its leading underscore
/// (a state passing `_country` on to its view's `country` parameter).
String _handedAs(String controller) {
  if (controller.contains('[')) return RegExp.escape(controller);
  final bare = RegExp.escape(controller.replaceFirst(RegExp('^_'), ''));
  return '_?$bare';
}

/// Whether [controller] is handed to the country lookup or to the phone
/// field's country somewhere in [code].
bool _handedToCountryInput(String code, String controller) {
  final name = _handedAs(controller);
  final asLookup = RegExp('\\bcontroller:\\s*$name(?![\\w\\[])');
  final asPhone = RegExp('\\bcountry:\\s*$name(?![\\w\\[])');
  return _calls(code, 'CountryField').any(asLookup.hasMatch) ||
      _calls(code, 'PhoneField').any(asPhone.hasMatch);
}

/// A label of its own in the arguments of a country lookup, or taken by the
/// lookup's constructor.
final _ownLabel = RegExp(r'[(,{]\s*label\s*:|\bthis\s*\.\s*label\b|\bsuper\s*\.\s*label\b');

/// Whether a country lookup in [code] is given, or takes, a label of its own.
bool _labelsACountry(String code) => _calls(code, 'CountryField').any(_ownLabel.hasMatch);

/// Whether the public field [controller] of a class is handed through an
/// instance of it (`form.country`) to the country lookup or the phone field
/// in one of [codes]: a screen's form object owns the controller, a tile of
/// the screen shows it.
bool _handedThroughInstance(Iterable<String> codes, String controller) {
  if (controller.startsWith('_') || controller.contains('[')) return false;
  final name = RegExp.escape(controller);
  final asLookup = RegExp(
    '\\bcontroller:\\s*\\w+(?:\\.\\w+)*\\.$name(?![\\w\\[])',
  );
  final asPhone = RegExp('\\bcountry:\\s*\\w+(?:\\.\\w+)*\\.$name(?![\\w\\[])');
  return codes.any(
    (code) =>
        _calls(code, 'CountryField').any(asLookup.hasMatch) ||
        _calls(code, 'PhoneField').any(asPhone.hasMatch),
  );
}

void main() {
  final sources = [
    for (final f in handWrittenDartFiles('lib'))
      if (!_owners.contains(_relative(f.path)) &&
          !_relative(f.path).startsWith(_catalogueDir))
        (path: _relative(f.path), code: _code(f.readAsStringSync())),
  ]..sort((a, b) => a.path.compareTo(b.path));

  test('no file outside the country and phone fields builds country options '
      'from a catalogue (ceiling 0)', () {
    final found = [
      for (final s in sources)
        for (final m in _optionsFromCatalogue.allMatches(s.code))
          '${s.path}:${'\n'.allMatches(s.code.substring(0, m.start)).length + 1}: '
              '${m.group(0)!.replaceAll(RegExp(r'\s+'), ' ')}',
    ];
    expect(
      found,
      isEmpty,
      reason:
          'a country is chosen in CountryField (lib/core/ui/country_field.dart), '
          'with CountryList.operating for the business and its sites and '
          'CountryList.postal for parties and addresses:\n${found.join('\n')}',
    );
  });

  test('no screen builds country options from the installed VAT filings '
      '(ceiling 0)', () {
    final found = [
      for (final s in sources)
        if (_isPresentation(s.path))
          for (final m in _optionsFromFilings.allMatches(s.code))
            '${s.path}:${'\n'.allMatches(s.code.substring(0, m.start)).length + 1}: '
                '${m.group(0)!.replaceAll(RegExp(r'\s+'), ' ')}',
    ];
    expect(
      found,
      isEmpty,
      reason:
          'the country of a VAT filing is chosen in CountryField with '
          'CountryList.filing:\n${found.join('\n')}',
    );
  });

  test('every country text controller is handed to CountryField or the '
      "phone field's country (ceiling 0)", () {
    final found = [
      for (final s in sources)
        for (final c in _countryControllers(s.code))
          if (!_handedToCountryInput(s.code, c) &&
              !_handedThroughInstance(sources.map((o) => o.code), c) &&
              !_handedThroughHelper.containsKey('${s.path}: $c'))
            '${s.path}: $c',
    ];
    expect(
      found,
      isEmpty,
      reason:
          'hand the controller to CountryField(controller: ...) or '
          'PhoneField(country: ...):\n${found.join('\n')}',
    );
  });

  test('no country lookup has a label of its own (ceiling 0)', () {
    final found = [
      for (final s in sources)
        if (_labelsACountry(s.code)) s.path,
      for (final f in handWrittenDartFiles('lib'))
        if (_relative(f.path) == 'lib/core/ui/country_field.dart' && _labelsACountry(_code(f.readAsStringSync())))
          _relative(f.path),
    ];
    expect(
      found,
      isEmpty,
      reason:
          'the country field is called "Country" in every form, by CountryField '
          'itself; say whose country it is in its helper:\n${found.join('\n')}',
    );
  });

  test('every helper exception still names a declared controller', () {
    final declared = {
      for (final s in sources)
        for (final c in _countryControllers(s.code)) '${s.path}: $c',
    };
    for (final entry in _handedThroughHelper.keys) {
      expect(declared, contains(entry), reason: 'drop the stale entry');
    }
  });

  test('the rules see what they look for', () {
    // Guards the patterns themselves: a rule that matches nothing passes
    // forever.
    const picker =
        'items: [for (final c in CountryCatalog.countries) (c.code, c.code)]';
    expect(_optionsFromCatalogue.hasMatch(picker), isTrue);
    expect(
      _optionsFromCatalogue.hasMatch('CountryCatalog.countries.first'),
      isFalse,
    );
    const filingPicker =
        'items: [for (final f in installedVatFilings) '
        '(f.descriptor.country, f.descriptor.country)]';
    expect(_optionsFromFilings.hasMatch(filingPicker), isTrue);
    expect(
      _optionsFromFilings.hasMatch(
        'installedVatFilings.map((f) => f.descriptor.country)',
      ),
      isTrue,
    );
    expect(
      _optionsFromFilings.hasMatch('installedVatFilings.first.descriptor'),
      isFalse,
    );
    expect(
      _isPresentation(
        'lib/features/money/presentation/screens/vat_filing_profiles_screen.dart',
      ),
      isTrue,
    );
    expect(
      _isPresentation(
        'lib/features/money/application/jurisdiction/installed_coverage.dart',
      ),
      isFalse,
    );
    const bag =
        "final fields = FormControllers({'name': '', 'country': c});\n"
        "MasterDataField(controller: fields['country'])";
    expect(_countryControllers(bag), {"fields['country']"});
    expect(_handedToCountryInput(bag, "fields['country']"), isFalse);
    expect(_labelsACountry('CountryField(controller: c, label: l10n.siteCountry)'), isTrue);
    expect(_labelsACountry('const CountryField({super.key, required this.label})'), isTrue);
    expect(_labelsACountry('CountryField(controller: c, helper: l10n.siteLabel)'), isFalse);
    expect(
      _handedToCountryInput(
        "CountryField(helper: l, controller: fields['country'])",
        "fields['country']",
      ),
      isTrue,
    );
    expect(
      _handedToCountryInput(
        'PhoneField(number: _n, country: _phoneCountry)',
        '_phoneCountry',
      ),
      isTrue,
    );
    expect(
      _handedToCountryInput(
        'CountryField(controller: countryText)',
        '_countryText',
      ),
      isTrue,
    );
    expect(
      _handedThroughInstance([
        'CountryField(controller: form.country)',
      ], 'country'),
      isTrue,
    );
    expect(
      _handedThroughInstance([
        'CountryField(controller: form.country)',
      ], '_country'),
      isFalse,
      reason: 'a private controller is handed in its own library only',
    );
  });
}
