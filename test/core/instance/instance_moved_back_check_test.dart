// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of the installation names a business that moved away and is here again with a restored backup: where it lives now, and
// whether it is at rest. None is no line, and the title, which a scheduled run publishes, never holds the name.
import 'dart:convert';

import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_moved_back_check.dart';
import 'package:deskilo/features/profile/presentation/widgets/instance_doctor_panel.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The row the database answers with about [businesses]; the cell is broken into lines as the database does it.
List<Map<String, Object?>> _row(List<Map<String, Object?>> businesses) {
  final cell = base64.encode(utf8.encode(jsonEncode(businesses)));
  return [
    {'back': '${cell.substring(0, 4)}\n${cell.substring(4)}'},
  ];
}

/// One business that lives on a new server.
Map<String, Object?> _one({required bool atRest}) => {'name': 'Étage & Co', 'address': 'https://new.example.com', 'at_rest': atRest};

void main() {
  test('each business that came back is one finding with its new address, and the title keeps its name', () {
    final found = checkMovedBack(_row([_one(atRest: true), _one(atRest: false)]));
    expect(found.map((f) => (f.level, f.facts.last)), [(DoctorLevel.warn, true), (DoctorLevel.warn, false)]);
    for (final f in found) {
      expect(f.title, isNot(contains('Étage')));
      expect(f.detail, contains('Étage & Co lives at https://new.example.com now'));
    }
    expect(found.first.detail, contains('stays at rest'));
    expect(found.last.detail, contains('missing on the new server'));
  });

  test('none came back, and a server older than the question: no line', () {
    expect(checkMovedBack(_row([_one(atRest: true)].sublist(1))), isEmpty);
    expect(checkMovedBack(const [{'back': null}]), isEmpty);
    expect(checkMovedBack(const []), isEmpty);
  });

  test('the doctor asks it beside its other questions, and one that fails keeps the others', () async {
    final api = FakeSupabaseManagement()..onQuery = (ref, sql) => sql == movedBackSql ? _row([_one(atRest: true)]) : [];
    expect((await InstanceDoctor(api).examine('p1')).where((f) => f.words == DoctorWords.movedBack), hasLength(1));
    api.failQueryContaining = 'businesses_back';
    final without = await InstanceDoctor(api).examine('p1');
    expect(without.where((f) => f.words == DoctorWords.movedBack), isEmpty);
    expect(without.where((f) => f.facts.contains(DoctorProbe.movedBack)), hasLength(1));
    expect(without.length, greaterThan(1));
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('Diagnostics says it in ${locale.languageCode}', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      await pumpApp(
        tester,
        Scaffold(body: SingleChildScrollView(child: InstanceDoctorPanel(api: FakeSupabaseManagement(), projectRef: 'abc'))),
        size: const Size(390, 844),
        locale: locale,
        overrides: [
          ...standardTestOverrides(),
          instanceDoctorRunnerProvider.overrideWithValue((api, ref) async => checkMovedBack(_row([_one(atRest: true), _one(atRest: false)]))),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('instance-doctor-run')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.instanceDoctorMovedBackTitle, skipOffstage: false), findsNWidgets(2));
      for (final said in [l10n.instanceDoctorMovedBackDetail, l10n.instanceDoctorMovedBackOpenDetail]) {
        expect(find.textContaining(said('Étage & Co', 'https://new.example.com'), skipOffstage: false), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
