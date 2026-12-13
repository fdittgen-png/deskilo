// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3215 — on Settings the help symbols of the rows share ONE x position, at a
// phone and a desktop width, in the languages with the longest labels: a
// switch row, a value row and a row with no trailing widget all line up, the
// symbol is reachable, and no label overflows. #4795 -- at the desk each
// section is a card in its own column of cards: the column holds in each card.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';

void main() {
  for (final width in [360.0, 1192.0]) {
    for (final locale in ['fr', 'de', 'it', 'es']) {
      testWidgets('$locale at ${width.toInt()} dp: Settings has one help column',
          (tester) async {
        tester.view.physicalSize = Size(width, 4800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final workspace = FakeWorkspaceRepository.withWorkspace()
          ..myMember = const Member(
            id: 'member-1',
            workspaceId: 'ws-1',
            userId: 'user-1',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          );
        await tester.pumpWidget(
          ProviderScope(
            overrides: standardTestOverrides(
              workspace: workspace,
              deviceLocale: Locale(locale),
            ),
            child: const DeskiloApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shell-settings-button')));
        await tester.pumpAndSettle();
        final groups = <List<double>>[];
        // The dots of section [id]: of its card at the desk, of the page on a phone.
        List<double> shownDots(String id) {
          final card = find.byKey(ValueKey('settings-personal-section-$id'));
          final dots = card.evaluate().isEmpty
              ? find.byType(HelpDot)
              : find.descendant(of: card, matching: find.byType(HelpDot));
          return [for (final e in dots.evaluate()) tester.getRect(find.byWidget(e.widget)).left];
        }
        await openSettingsSection(tester, 'membership');
        final status = find.byKey(const ValueKey('settings-profile-status-title'));
        await tester.ensureVisible(status);
        await tester.pump(const Duration(milliseconds: 300));
        // A row with a value under its title is among them.
        expect(find.descendant(of: status, matching: find.byType(HelpDot)), findsOneWidget);
        groups.add(shownDots('membership'));
        await openSettingsSection(tester, 'advanced');
        final front = find.byKey(const ValueKey('settings-front-camera'));
        await tester.ensureVisible(front);
        await tester.pump(const Duration(milliseconds: 300));
        // And a switch row.
        expect(find.descendant(of: front, matching: find.byType(HelpDot)), findsOneWidget);
        groups.add(shownDots('advanced'));

        final desk = find.byKey(const ValueKey('settings-personal-section-advanced')).evaluate().isNotEmpty;
        expect(desk, width > 1000);
        final checked = desk ? groups : [groups.expand((g) => g).toList()];
        for (final xs in checked) {
          expect(xs.length, greaterThanOrEqualTo(desk ? 1 : 4));
          for (final x in xs) {
            expect(x, closeTo(xs.first, 0.5));
          }
        }
        expect(groups.expand((g) => g).length, greaterThanOrEqualTo(2));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
