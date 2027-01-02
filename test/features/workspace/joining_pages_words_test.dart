// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages around joining say what is so: whoever waits has asked and has not joined; on the page of the joining code
// inviting is the one filled button, and changing the code stands in the menu and asks first.
import 'package:deskilo/features/workspace/presentation/screens/pending_approval_screen.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_code_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/code_change_question.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The element of a [ValueKey].
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late FakeWorkspaceRepository repo;

  /// Shows [page] of a business its owner has open.
  Future<void> pump(WidgetTester tester, Widget page, {Size size = const Size(390, 1400)}) async {
    repo = FakeWorkspaceRepository.withWorkspace();
    await pumpApp(tester, page, size: size, overrides: standardTestOverrides(workspace: repo));
    await tester.pumpAndSettle();
  }

  /// Opens the menu of the page and presses the line that changes the code.
  Future<void> askToChange(WidgetTester tester) async {
    await tester.tap(_key('workspace-code-more'));
    await tester.pumpAndSettle();
    await tester.tap(_key('workspace-code-edit'));
    await tester.pumpAndSettle();
  }

  testWidgets('whoever waits reads that they asked, never that they joined', (tester) async {
    await pump(tester, const PendingApprovalScreen());
    final name = repo.workspaces.first.name;
    expect(find.textContaining('You have asked to join $name.'), findsOneWidget);
    expect(find.textContaining('You have joined'), findsNothing);
  });

  for (final size in const [Size(390, 1400), Size(820, 1180), Size(1440, 900)]) {
    testWidgets('inviting is the one filled button of the page (${size.width})', (tester) async {
      await pump(tester, const WorkspaceCodeScreen(), size: size);
      expect(find.byWidgetPredicate((w) => w is FilledButton), findsOneWidget);
      expect(tester.widget(_key('invite-someone')), isA<FilledButton>());
      expect(_key('workspace-code-edit'), findsNothing);
      expect(find.textContaining('oworker'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('changing the code says what stops working, and goes on only after the yes', (tester) async {
    await pump(tester, const WorkspaceCodeScreen());
    final before = repo.workspaces.first.inviteCode;
    await askToChange(tester);
    expect(find.byType(CodeChangeQuestion), findsOneWidget);
    expect(
      find.text(
        'Every printed QR code and every message sent so far with the ID $before stops working. '
        'Personal invitations keep working.',
      ),
      findsOneWidget,
    );
    await tester.tap(_key('workspace-code-change-cancel'));
    await tester.pumpAndSettle();
    expect(_key('workspace-code-save'), findsNothing);
    expect(repo.workspaces.first.inviteCode, before);

    await askToChange(tester);
    await tester.tap(_key('workspace-code-change-go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText)), 'NEWCODE7');
    await tester.tap(_key('workspace-code-save'));
    await tester.pumpAndSettle();
    expect(repo.workspaces.first.inviteCode, 'NEWCODE7');
    expect(find.text('NEWCODE7'), findsOneWidget);
  });

  testWidgets('a personal Administrator code has no ID to change', (tester) async {
    await pump(tester, const WorkspaceCodeScreen());
    await tester.tap(find.byIcon(Icons.shield_outlined));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('workspace-code-more'), matching: find.byIcon(Icons.more_vert)), findsNothing);
  });
}
