// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place on My places in the narrowest window and with the words at twice their size, in the five languages: what does not
// fit beside the sign for more goes under it instead of over the edge.
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

/// Two places of this server: one that runs, and the test side of another, whose button has the longest words.
FakeWorkspaceRepository _places() {
  final repo = twoSpaces(serverDefault: null);
  repo.workspaces[0] = repo.workspaces[0].copyWith(networkId: '$_home:$_runs', environment: 'prod');
  repo.workspaces[1] = repo.workspaces[1].copyWith(networkId: '$_home:$_tests');
  return repo;
}

/// The same places as the account names them.
final _named = PersonalWorkspaceRefs.fromJson({
  'home': {'installation_id': _home},
  'refs': [
    for (final (id, name) in const [(_runs, 'Pézenas'), (_tests, 'Second Space')])
      {
        'network_id': '$_home:$id',
        'hosted_here': true,
        'label': name,
        'status': 'active',
        'freshness': 'local',
        'is_default': false,
        'is_favorite': false,
        'audience_fields': <String>[],
      },
  ],
});

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _runs = '00000000-0000-4000-8000-00002554c001';
const _tests = '00000000-0000-4000-8000-00002554c002';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('a place keeps its button in the window at 320 with doubled words, in $locale', (tester) async {
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final router = await pumpMeApp(
        tester,
        workspace: _places(),
        me: FakeMeRepository()..workspaceRefs = _named,
        size: const Size(320, 3000),
        opensOnPlan: false,
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), noMySessions],
      );
      await goTo(tester, router, '/me/spaces');
      final over = tester.takeException();
      expect(over, isNull, reason: over is FlutterError ? over.diagnostics.map((d) => d.toStringDeep()).join('\n') : null);
      final open = find.byWidgetPredicate(
        (w) => w is ButtonStyleButton && w.key.toString().contains('my-space-open-'),
      );
      expect(open, findsNWidgets(2));
      for (final button in open.evaluate()) {
        final at = tester.getRect(find.byWidget(button.widget));
        expect(MediaQuery.textScalerOf(button).scale(10), 20);
        expect(at.left, greaterThanOrEqualTo(0));
        expect(at.right, lessThanOrEqualTo(320));
      }
    });
  }
}
