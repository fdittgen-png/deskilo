// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S7 -- the directory's onOpenPlace: a page that holds Discover may open a place its own way (Me: in its peek).
// Given, a place's View calls it with that place and pushes no page; not given, View pushes the place's page as before.
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/directory_screen.dart';
import 'package:deskilo/features/directory/presentation/public_workspace_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _one = PublicWorkspace(
  'one',
  'https://host.example',
  'sb_publishable_test',
  {'name': 'Office one', 'host_type': 'company'},
);

Finder get _view =>
    find.byKey(ValueKey('directory-view-${_one.source}/${_one.id}'));

Future<void> _show(WidgetTester tester, Widget screen) async {
  await pumpApp(
    tester,
    screen,
    overrides: standardTestOverrides(
      auth: FakeAuthRepository.signedIn(),
      directory: FakeDirectoryRepository()..cards.add(_one),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_view);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a given onOpenPlace is used instead of the page', (
    tester,
  ) async {
    final opened = <PublicWorkspace>[];
    await _show(
      tester,
      DirectoryScreen(onOpenPlace: (_, place) => opened.add(place)),
    );
    expect(opened.map((p) => p.id), ['one']);
    expect(
      find.byType(PublicWorkspaceView),
      findsNothing,
      reason: 'no page was pushed',
    );
  });

  testWidgets('without one, View pushes the place\'s page as before', (
    tester,
  ) async {
    await _show(tester, const DirectoryScreen());
    expect(find.byType(PublicWorkspaceView), findsOneWidget);
  });
}
