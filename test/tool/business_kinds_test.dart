// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's profiles and the app's list of countries with a till are what the migrations say: both generated files are
// compared with the text the generator writes now, the profiles are read back from the migration by a second, simpler
// reading, and the countries are the ones the server's own function is asked for in the pgTAP file.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/country/till_countries.g.dart';
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_business_kinds.dart';

void main() {
  test('both files are what the generator writes', () {
    const again = 'run: dart run tool/build_business_kinds.dart';
    expect(File(businessKindProfilesPath).readAsStringSync(), businessKindProfilesSource(businessKindProfilesOf('.')), reason: again);
    expect(File(tillCountriesPath).readAsStringSync(), tillCountriesSource(tillCountriesOf('.')), reason: again);
  });

  test('the migration and the Demo hold the same profiles, both ways', () {
    final newest = Directory('supabase/migrations').listSync().whereType<File>()
        .where((f) => f.readAsStringSync().contains('-- BEGIN BUSINESS KIND PROFILES'))
        .map((f) => f.path)
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final server = {
      for (final line in File(newest).readAsLinesSync())
        if (line.startsWith("  ('") && line.contains('{"placeBooking"'))
          line.split("'")[1]: jsonDecode(line.substring(line.indexOf('{'), line.lastIndexOf('}') + 1)),
    };
    expect(server, hasLength(8));
    expect(businessKindProfiles, server);
  });

  test('every key of a profile is a feature of this app, and its requirements are in the same profile', () {
    final byKey = WorkspaceFeature.values.asNameMap();
    for (final MapEntry(key: kind, value: profile) in businessKindProfiles.entries) {
      for (final MapEntry(:key, value: on) in profile.entries) {
        expect(byKey.keys, contains(key), reason: kind);
        if (!on) continue;
        for (final needed in requirementChain(byKey[key]!)) {
          expect(profile[needed.dbKey], isTrue, reason: '$kind: $key needs ${needed.dbKey}');
        }
      }
    }
  });

  test('the server is asked for the same countries with a till', () {
    final pgtap = File('supabase/tests/database/976_kind_profile_requirements.sql').readAsStringSync();
    final asked = RegExp(r"public\.country_has_till\(c\.code\)\), '([A-Z ]+)'").firstMatch(pgtap)?.group(1);
    expect(asked?.split(' ').toSet(), countriesWithTill);
  });
}
