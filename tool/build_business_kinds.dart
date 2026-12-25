// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Three facts the app needs without a server, written from the migrations that decide them:
//  * the profile of every kind of business, from the block between the two "BUSINESS KIND PROFILES" lines of the newest
//    migration that holds one: the Demo sets its businesses up with it;
//  * the countries whose shops can sell at a till, from the server's counter registry: a proposal leaves the till off
//    elsewhere, as `public.country_has_till` does;
//  * the kinds of activity a business that gives sessions can have (public.session_variants), from the block between the
//    two "SESSION VARIANTS" lines of the newest migration that holds one: what each offers first and which words it uses.
// test/tool/business_kinds_test.dart compares the files with the migrations; the pgTAP file
// 976_kind_profile_requirements.sql asks the server's function for the same countries.
//
//   dart run tool/build_business_kinds.dart
import 'dart:convert';
import 'dart:io';

import 'country_operations/sources.dart' show counterRegistry;

const businessKindProfilesPath = 'lib/core/demo/data/business_kind_profiles.g.dart';
const tillCountriesPath = 'lib/core/country/till_countries.g.dart';
const sessionVariantsPath = 'lib/features/workspace/domain/session_variants.g.dart';

final _block = RegExp(r'^-- BEGIN BUSINESS KIND PROFILES\b.*\n([\s\S]*?)^-- END BUSINESS KIND PROFILES$', multiLine: true);
final _row = RegExp(r"^ *\('(\w+)', '(\{.*\})'::jsonb\),?$", multiLine: true);

final _variantBlock = RegExp(r'^-- BEGIN SESSION VARIANTS\b.*\n([\s\S]*?)^-- END SESSION VARIANTS$', multiLine: true);
const _word = r"(null|'[a-z][a-z_]+')";
final _variantRow = RegExp(
  "^  \\('([a-z][a-z_]+)', '([a-z][a-z_]+)', '(class|appointment)', $_word, $_word, $_word, "
  r"'\{((?:[a-z][a-z_]+(?:,[a-z][a-z_]+)*)?)\}', (\d+), (true|false)\),?$",
);

/// A row of public.session_variants as the block of a migration writes it.
typedef SessionVariantRow = ({
  String code,
  String family,
  String usualOffer,
  String? personWord,
  String? sessionWord,
  String? clientWord,
  List<String> starterCategories,
  bool active,
});

/// The migrations of the repository at [root], the oldest first.
List<File> _migrations(String root) =>
    [
      for (final f in Directory('$root/supabase/migrations').listSync().whereType<File>())
        if (f.path.endsWith('.sql')) f,
    ]..sort((a, b) => _number(a).compareTo(_number(b)));

/// The number a migration's file name starts with.
int _number(File f) => int.tryParse(f.uri.pathSegments.last.split('_').first) ?? 0;

/// The profiles by kind, in the order of the block of the newest migration that holds one. A line of the block that names
/// a kind and is not read is refused: a profile left out would look like a kind that proposes nothing.
Map<String, Map<String, bool>> businessKindProfilesOf(String root) {
  for (final f in _migrations(root).reversed) {
    final block = _block.firstMatch(f.readAsStringSync())?.group(1);
    if (block == null) continue;
    final rows = _row.allMatches(block).toList();
    final named = RegExp(r"^ *\('", multiLine: true).allMatches(block).length;
    if (rows.isEmpty || rows.length != named) throw StateError('${f.path}: ${rows.length} of $named profiles read');
    return {for (final r in rows) r.group(1)!: (jsonDecode(r.group(2)!) as Map).cast<String, bool>()};
  }
  throw StateError('no migration holds the profiles of the kinds of business');
}

/// The countries where a receipt is supported under at least one declared case, sorted.
List<String> tillCountriesOf(String root) => [
  for (final MapEntry(key: country, value: regimes) in counterRegistry(root).entries)
    if (regimes.values.any((rows) => rows.any((r) => r.operation == 'issue_receipt' && r.supported))) country,
]..sort();

/// The kinds of activity of the newest migration that holds their block, in its order.
List<SessionVariantRow> sessionVariantsOf(String root) {
  for (final f in _migrations(root).reversed) {
    final block = _variantBlock.firstMatch(f.readAsStringSync())?.group(1);
    if (block != null) return parseSessionVariants(block);
  }
  throw StateError('no migration holds the kinds of activity');
}

/// The rows of [block], the text between the two lines. Every line is a row: one that is not read is refused, and so are a
/// code that is there twice and a row out of its order, because a row left out would look like a kind that does not exist.
List<SessionVariantRow> parseSessionVariants(String block) {
  String? word(String sql) => sql == 'null' ? null : sql.substring(1, sql.length - 1);
  final rows = <SessionVariantRow>[];
  final codes = <String>{};
  var last = -1;
  for (final line in const LineSplitter().convert(block)) {
    final m = _variantRow.firstMatch(line);
    if (m == null) throw StateError('a kind of activity is not read: $line');
    final order = int.parse(m.group(8)!);
    if (!codes.add(m.group(1)!)) throw StateError('a kind of activity is there twice: $line');
    if (order <= last) throw StateError('a kind of activity is out of its order: $line');
    last = order;
    final categories = m.group(7)!;
    rows.add((
      code: m.group(1)!,
      family: m.group(2)!,
      usualOffer: m.group(3)!,
      personWord: word(m.group(4)!),
      sessionWord: word(m.group(5)!),
      clientWord: word(m.group(6)!),
      starterCategories: categories.isEmpty ? const [] : categories.split(','),
      active: m.group(9) == 'true',
    ));
  }
  if (rows.isEmpty) throw StateError('the block of the kinds of activity is empty');
  return rows;
}

String _head(String about) =>
    '''
// SPDX-License-Identifier: AGPL-3.0-or-later
// GENERATED by `dart run tool/build_business_kinds.dart` -- do not edit.
//
$about
''';

/// The Dart file of the profiles.
String businessKindProfilesSource(Map<String, Map<String, bool>> profiles) {
  final b = StringBuffer(_head('// What each kind of business proposes to switch on (true) and off (false), as the newest migration gives it.'))
    ..writeln('const Map<String, Map<String, bool>> businessKindProfiles = {');
  profiles.forEach((kind, profile) {
    b.writeln("  '$kind': {");
    profile.forEach((feature, on) => b.writeln("    '$feature': $on,"));
    b.writeln('  },');
  });
  return (b..writeln('};')).toString();
}

/// The Dart file of the countries with a till.
String tillCountriesSource(List<String> countries) =>
    '${_head('// The countries whose shops can sell at a till: the server supports a receipt there.')}'
    "const Set<String> countriesWithTill = {${countries.map((c) => "'$c'").join(', ')}};\n";

/// The Dart file of the kinds of activity.
String sessionVariantsSource(List<SessionVariantRow> rows) {
  String text(String? value) => value == null ? 'null' : "'$value'";
  final b = StringBuffer(_head('// The kinds of activity a business that gives sessions can have, as the newest migration gives them.'))
    ..write('''

/// A kind of activity: the kind of business it works like ([family]), what it offers first ([usualOffer], as
/// `services.offered_as` names it), the keys of its words (null: the word of the product), the categories it starts with,
/// and whether it can be chosen.
typedef SessionVariant = ({
  String family,
  String usualOffer,
  String? personWord,
  String? sessionWord,
  String? clientWord,
  List<String> starterCategories,
  bool active,
});

/// Every kind of activity by its code, in the order they are offered.
const Map<String, SessionVariant> sessionVariants = {
''');
  for (final r in rows) {
    b.write('''
  '${r.code}': (
    family: '${r.family}',
    usualOffer: '${r.usualOffer}',
    personWord: ${text(r.personWord)},
    sessionWord: ${text(r.sessionWord)},
    clientWord: ${text(r.clientWord)},
    starterCategories: [${r.starterCategories.map(text).join(', ')}],
    active: ${r.active},
  ),
''');
  }
  return (b..writeln('};')).toString();
}

void main() {
  File(businessKindProfilesPath).writeAsStringSync(businessKindProfilesSource(businessKindProfilesOf('.')));
  File(tillCountriesPath).writeAsStringSync(tillCountriesSource(tillCountriesOf('.')));
  File(sessionVariantsPath).writeAsStringSync(sessionVariantsSource(sessionVariantsOf('.')));
}
