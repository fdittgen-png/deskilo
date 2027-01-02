// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The button that shows whose map it is speaks the language of the person, and so does the one that closes it.
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/directory_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/device_answers.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _nord = PublicWorkspace('nord', 'https://host.example', 'key', {
  'name': 'Atelier Nord',
  'latitude': '50.63',
  'longitude': '3.06',
});

void main() {
  setUp(leaveTheFolderQuestionOpen);
  testWidgets('the credits of the map have German names in German', (tester) async {
    await pumpApp(
      tester,
      Scaffold(body: DirectoryMap(workspaces: const [_nord], selected: null, onSelect: (_) {})),
      overrides: standardTestOverrides(),
      locale: const Locale('de'),
    );
    await tester.tap(find.byTooltip('Quellen der Karte'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Attributions'), findsNothing);
    expect(find.byTooltip('Schließen'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsWidgets);
  });
}
