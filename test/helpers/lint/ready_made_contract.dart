// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a ready-made configuration of a kind of business must hold, beside the
// contract of every builtin: its words in five languages, the kinds it is
// meant for, rows known by their key, and no price, rate or person.

/// The languages every text stands in beside its English one.
const readyMadeLanguages = ['de', 'es', 'fr', 'it'];

final _rowKey = RegExp(r'^r[0-9a-f]{32}$');

/// What a file must not state: an amount or a rate, and what is somebody's.
final _neverStated = RegExp(
    r'(^|_)(price|cents|minor|percent|vat|currency|email|phone|street|city|address|iban|teacher|practitioner|member)($|_)');

/// Every name and label in [data], as the server looks for them.
Set<String> shownTexts(Object? data) => {
      if (data is List) for (final e in data) ...shownTexts(e),
      if (data is Map)
        for (final MapEntry(:key, :value) in data.entries)
          if ((key == 'name' || key == 'label') && value is String)
            value
          else
            ...shownTexts(value),
    };

/// The problems of the ready-made configuration [t], none when it is right.
/// [kinds] are the features each kind of business starts with, by its code.
List<String> checkReadyMade(Map<String, dynamic> t, Map<String, Map<String, bool>> kinds) {
  final out = <String>[];
  void fail(String what) => out.add('${t['key']}: $what');
  final configuration = t['configuration'] as Map;
  final workspace = configuration['workspace'] as Map;
  final tables = configuration['tables'] as Map;

  final meant = [for (final k in t['kinds'] as List? ?? const []) '$k'];
  if (meant.isEmpty) fail('names no kind of business');
  for (final k in meant) {
    if (!kinds.containsKey(k)) fail('kind "$k" is not one the server knows');
  }
  if (meant.isNotEmpty && workspace['business_kind'] != meant.first) fail('is not of the kind it is meant for');
  final flags = workspace['feature_flags'] as Map;
  for (final MapEntry(:key, :value) in (kinds[meant.firstOrNull] ?? const <String, bool>{}).entries) {
    if (flags[key] != value) fail('feature "$key" is not as the kind has it');
  }

  final words = t['words'] as Map? ?? const {};
  final shown = {'${t['name']}', '${t['description']}', ...shownTexts(configuration), ...shownTexts(t['floor_plan'])};
  for (final text in shown.difference({for (final k in words.keys) '$k'})) {
    fail('"$text" has no translation');
  }
  for (final MapEntry(:key, :value) in words.entries) {
    if (!shown.contains(key)) fail('the words "$key" are shown nowhere');
    for (final l in readyMadeLanguages) {
      if ('${(value as Map)[l] ?? ''}'.trim().isEmpty) fail('"$key" is missing in $l');
    }
  }

  final keys = <String>{};
  for (final MapEntry(key: table, value: rows) in tables.entries) {
    for (final row in rows as List) {
      final k = '${(row as Map)['row_key']}';
      if (!_rowKey.hasMatch(k) || !keys.add(k)) fail('$table: "$k" is not a key of its own');
      for (final f in row.keys.where((f) => _neverStated.hasMatch('$f'))) {
        fail('$table states "$f"');
      }
    }
  }
  for (final MapEntry(key: table, value: rows) in tables.entries) {
    for (final row in rows as List) {
      for (final f in const ['activity', 'group', 'item', 'rooms', 'activities']) {
        final named = (row as Map)[f];
        for (final k in named is List ? named : [?named]) {
          if (!keys.contains(k)) fail('$table: $f names a row that is not in the file');
        }
      }
    }
  }
  if (tables.containsKey('vat_rates')) fail('states a tax rate');
  if ((configuration['holidays'] as Map?)?.containsKey('country') ?? true) fail('the holidays are not those of the country of the business');
  return out;
}
