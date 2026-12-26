// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item is saved with the values the form showed, so that two people do not undo each other. A write of the table
// itself compares nothing: the app has one, the save of a server that cannot compare yet, and it stays the only one.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// A write of the table of the items, over as many lines as it takes.
final _write = RegExp(
  r'''\.from\(\s*(?:ServerTable\.services|'services'|"services")\s*,?\s*\)\s*\.(?:insert|update|upsert|delete)\(''',
);

/// The save of a server that cannot compare yet.
const _released = 'lib/features/money/data/supabase_commercial_terms_repository.dart';

/// Where in [source] the table of the items is written directly.
Iterable<Match> _writes(String source) => _write.allMatches(source);

void main() {
  test('nothing in the app writes an item directly but the save of a server that cannot compare yet', () {
    final found = {
      for (final file in handWrittenDartFiles('lib'))
        if (_writes(file.readAsStringSync()).length case final count when count > 0) file.path.replaceAll(r'\', '/'): count,
    };
    expect(found, {_released: 1}, reason: 'change an item through CommercialTermsRepository.updateService');
  });

  test('a direct write is found, whatever its form, and a read is not', () {
    expect(_writes("client.from('services').update({'price_cents': 480})"), hasLength(1));
    expect(_writes('client\n    .from(ServerTable.services)\n    .upsert(row)'), hasLength(1));
    expect(_writes('client.from("services").delete().eq(a, b)'), hasLength(1));
    expect(_writes("client.from('services').select().eq('id', id)"), isEmpty);
    expect(_writes("client.from('service_categories').update(row)"), isEmpty);
  });
}
