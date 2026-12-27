// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app bar's space chip fits whatever title box the bar leaves it: on a
// 360 px screen with twice the text and the web shell's drawer button and
// actions beside it, the chip drops the space's avatar and the business's
// line (the drawer names it, #3788) and keeps the page's name, so nothing
// overflows; on a roomy bar the ring stays.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/app/shell/space_chip.dart';
import 'package:deskilo/core/ui/business_icon.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_avatar.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The current space; with [branded] it wears a colour and a pattern, so
/// the chip has its ring.
FakeWorkspaceRepository _space({required bool branded}) {
  final repo = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {'workspaceBranding': branded},
  );
  if (branded) {
    repo.workspaces[0] = repo.workspaces[0].copyWith(
      branding: const {'seed_color': '#0F766E', 'pattern': 'stripes'},
    );
  }
  return repo;
}

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  required double textScale,
  required bool branded,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: _space(branded: branded)),
        webShellProvider.overrideWithValue(true),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _ring => find.byKey(const ValueKey('space-chip-brand'));
Finder get _name => find.byKey(const ValueKey('space-chip-name'));
Finder get _avatar => find.descendant(
  of: find.byKey(const ValueKey('space-chip')),
  matching: find.byType(WorkspaceAvatar),
);

void main() {
  for (final branded in [false, true]) {
    testWidgets('on a 360 px screen with twice the text the chip fits '
        '(${branded ? 'a branded space' : 'a plain space'}): the avatar is '
        'dropped, the business line left out, nothing overflows', (
      tester,
    ) async {
      await _pump(tester, width: 360, textScale: 2, branded: branded);
      expect(tester.takeException(), isNull, reason: 'nothing overflows');
      expect(_name, findsNothing, reason: 'the drawer names the business');
      expect(find.byKey(const ValueKey('space-chip-page')), findsOneWidget);
      expect(_avatar, findsNothing, reason: 'no room for the avatar');
      expect(_ring, findsNothing);
    });
  }

  testWidgets('on a roomy bar the space keeps its ring', (tester) async {
    // Below the desk (#3603), whose top bar names the place instead.
    await _pump(tester, width: 800, textScale: 1, branded: true);
    expect(tester.takeException(), isNull);
    expect(_ring, findsOneWidget);
    expect(_avatar, findsOneWidget);
    expect(_name, findsOneWidget);
    // a business is a square with round corners, a person a circle: the ring keeps the shape of what it holds
    final edge = tester.widget<ClipRRect>(find.descendant(of: _ring, matching: find.byType(ClipRRect)).first);
    expect(edge.borderRadius, BusinessIcon.cornersOf(tester.getSize(_ring).width));
  });

  testWidgets('a page name a little too long for its box shrinks; one far '
      'too long is cut at its own size and still read whole', (tester) async {
    const title = 'Arbeitsbereichseinstellungen';
    final page = find.byKey(const ValueKey('space-chip-page'));
    Future<void> pump(double width) => pumpApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: const SpaceChip(tabTitle: title),
          ),
        ),
      ),
      overrides: [currentWorkspaceProvider.overrideWith((ref) async => null)],
    );
    await pump(600);
    await tester.pumpAndSettle();
    final whole = tester.getSize(page).width;

    // nine tenths of its width: it shrinks, and nothing is cut
    await pump(whole * 0.9);
    await tester.pumpAndSettle();
    expect(
      find.ancestor(of: page, matching: find.byType(FittedBox)),
      findsOneWidget,
    );
    expect(tester.widget<Text>(page).overflow, isNull);

    // half of its width: shrinking that far would make it smaller than the
    // text around it, so it keeps its size, is cut, and says its whole name
    await pump(whole * 0.5);
    await tester.pumpAndSettle();
    expect(
      find.ancestor(of: page, matching: find.byType(FittedBox)),
      findsNothing,
    );
    final cut = tester.widget<Text>(page);
    expect(cut.overflow, TextOverflow.ellipsis);
    expect(cut.semanticsLabel, title);
  });
}
