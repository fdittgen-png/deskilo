// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4879 -- the workspace code page in the Demo: its code exists only in the Demo, so no QR code and no shared image name
// a server with it; a sentence says the code joins nobody. Outside the Demo the page shows its QR code as before.
import 'package:deskilo/core/demo/demo_entry.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_code_screen.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Future<void> _open(WidgetTester tester, {required bool demo}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember = workspace.myMember.copyWith(
    isOwner: true,
    isAdmin: true,
  );
  await pumpApp(
    tester,
    const WorkspaceCodeScreen(),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      if (demo) demoEntryProvider.overrideWith(_InDemo.new),
    ],
  );
  // the business, then its server: the page shows no code before it knows both
  await tester.pumpAndSettle();
}

class _InDemo extends DemoEntry {
  @override
  bool build() => true;
}

void main() {
  testWidgets(
    'outside the Demo the page shows its QR code and offers it as an image',
    (tester) async {
      await _open(tester, demo: false);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('workspace-code-share-png')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace-code-demo-no-qr')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'in the Demo no QR code names a server: the page says the code joins nobody',
    (tester) async {
      await _open(tester, demo: true);
      expect(find.byType(QrImageView), findsNothing);
      expect(
        find.byKey(const ValueKey('workspace-code-share-png')),
        findsNothing,
      );
      expect(find.text(_en.workspaceCodeDemoNoQr), findsOneWidget);
      expect(
        find.text('GOODCODE22'),
        findsOneWidget,
        reason: 'the code itself is still shown, to try typing it',
      );
    },
  );
}
