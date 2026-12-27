// SPDX-License-Identifier: AGPL-3.0-or-later
//
// My places while a search or a view narrows it: the line under the name counts what is shown of all there are, and a
// search that finds nothing offers the way back and the way on. Success (some of all), refusal (none, with both buttons)
// and recovery (cleared, everything is there again; in Discover the words are asked for at once).
import 'package:deskilo/features/directory/presentation/directory_screen.dart';
import 'package:deskilo/features/directory/providers/discovery_search_providers.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _one = '00000000-0000-4000-8000-00005631c001';
const _two = '00000000-0000-4000-8000-00005631c002';

Finder _key(String key) => find.byKey(ValueKey(key));

/// One place as the personal home names it.
Map<String, Object?> _ref(String workspace, String label) => {
  'network_id': '$_home:$workspace',
  'hosted_here': true,
  'label': label,
  'status': 'active',
  'freshness': 'local',
  'is_default': false,
  'is_favorite': false,
  'audience_fields': <String>[],
};

/// My places at the desk with two places, Pézenas and Second Space.
Future<GoRouter> _pump(WidgetTester tester) async {
  final repo = twoSpaces(serverDefault: null);
  repo.workspaces[0] = repo.workspaces[0].copyWith(networkId: '$_home:$_one', environment: 'prod');
  repo.workspaces[1] = repo.workspaces[1].copyWith(networkId: '$_home:$_two');
  final router = await pumpMeApp(
    tester,
    workspace: repo,
    me: FakeMeRepository()
      ..workspaceRefs = PersonalWorkspaceRefs.fromJson({
        'home': {'installation_id': _home},
        'refs': [_ref(_one, 'Pézenas'), _ref(_two, 'Second Space')],
      }),
    size: const Size(1440, 1600),
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/spaces');
  return router;
}

/// What the line under the name says.
String? _count(WidgetTester tester) => tester.widget<Text>(_key('my-spaces-count')).data;

Future<void> _search(WidgetTester tester, String words) async {
  await tester.enterText(_key('my-spaces-search'), words);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The view of the places I once belonged to: in sight where all views have room, behind the chosen one elsewhere.
Future<void> _history(WidgetTester tester) async {
  if (_key('my-spaces-filter-history').evaluate().isEmpty) await _tap(tester, 'me-choice-menu');
  await _tap(tester, 'my-spaces-filter-history');
}

void main() {
  testWidgets('the line counts what is shown of all, for the words and for a view, and all of them again after', (
    tester,
  ) async {
    await _pump(tester);
    expect(_count(tester), '2 places');
    await _search(tester, 'second');
    expect(_count(tester), '1 of 2');
    await _search(tester, 'zeta');
    expect(_count(tester), '0 of 2');
    await _search(tester, '');
    expect(_count(tester), '2 places');
    await _history(tester);
    expect(_count(tester), '0 of 2');
  });

  testWidgets('a search that finds nothing is cleared from where it says so', (tester) async {
    await _pump(tester);
    await _history(tester);
    await _search(tester, 'zeta');
    expect(_key('my-spaces-no-match'), findsOneWidget);
    await _tap(tester, 'my-spaces-no-match-clear');
    expect(_key('my-spaces-no-match'), findsNothing);
    expect(_count(tester), '2 places');
    expect(tester.widget<TextField>(_key('my-spaces-search')).controller?.text, isEmpty);
  });

  testWidgets('Look in Discover takes the words along, also into a Discover that was open before', (tester) async {
    final router = await _pump(tester);
    for (final words in ['zeta', 'omega']) {
      await goTo(tester, router, '/me/spaces');
      await _search(tester, words);
      await _tap(tester, 'my-spaces-no-match-discover');
      expect(router.state.uri.path, '/me/discover');
      expect(tester.widget<TextField>(_key('directory-portal-search-2')).controller?.text, words);
      final container = ProviderScope.containerOf(tester.element(find.byType(DirectoryScreen)));
      expect(container.read(discoverySearchProvider).filter.query, words);
    }
  });
}
