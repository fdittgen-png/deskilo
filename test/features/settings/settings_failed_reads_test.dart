// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4649 -- a read that failed is never an endless spinner, an empty card or "none": it says so, with Try again,
// and Try again shows the answer once the read succeeds.
import 'package:deskilo/core/scan/scan_prefs.dart';
import 'package:deskilo/features/money/presentation/screens/legal_identity_screen.dart';
import 'package:deskilo/features/profile/presentation/widgets/rights_requests_tile.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/stock/presentation/stock_scan_settings.dart';
import 'package:deskilo/features/workspace/presentation/screens/payment_methods_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _retry = ValueKey('inline-banner-action');

/// Frames enough for a page, a dialog or a read to land, bounded.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

class _Store implements ScanPrefsStore {
  bool fails = true;

  @override
  Future<ScanPrefs> read() async => fails
      ? throw StateError('the device store cannot be read')
      : const ScanPrefs();

  @override
  Future<void> write(ScanPrefs prefs) async {}
}

void main() {
  for (final (name, page, saveKey) in [
    (
      'payment instructions',
      const PaymentMethodsScreen() as Widget,
      'payment-methods-save',
    ),
    ('legal identity', const LegalIdentityScreen(), 'legal-identity-save'),
  ]) {
    testWidgets(
      '$name: a business that cannot be read says so with Try again, and Try again shows the page',
      (tester) async {
        var fails = true;
        final workspace = FakeWorkspaceRepository.withWorkspace();
        await pumpApp(
          tester,
          page,
          size: const Size(900, 1800),
          overrides: [
            ...standardTestOverrides(workspace: workspace),
            currentWorkspaceProvider.overrideWith(
              (ref) async => fails
                  ? throw StateError('the business cannot be read')
                  : workspace.workspaces.first,
            ),
          ],
        );
        await _settle(tester);
        expect(
          find.byKey(_retry),
          findsOneWidget,
          reason: 'a failure, not a spinner',
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byKey(ValueKey(saveKey)), findsNothing);

        fails = false;
        await tester.tap(find.byKey(_retry));
        await _settle(tester);
        expect(find.byKey(ValueKey(saveKey)), findsOneWidget);
      },
    );
  }

  testWidgets(
    'the scanner settings that cannot be read say so with Try again, never an empty card',
    (tester) async {
      final store = _Store();
      await pumpApp(
        tester,
        const Scaffold(body: SingleChildScrollView(child: StockScanSettings())),
        overrides: [
          ...standardTestOverrides(),
          scanPrefsStoreProvider.overrideWithValue(store),
        ],
      );
      await _settle(tester);
      expect(find.byKey(_retry), findsOneWidget);

      store.fails = false;
      await tester.tap(find.byKey(_retry));
      await _settle(tester);
      expect(find.byKey(_retry), findsNothing);
      expect(
        find.byType(TextField),
        findsWidgets,
        reason: 'the settings themselves',
      );
    },
  );

  testWidgets(
    'rights requests that cannot be read are not "none": they say so with Try again',
    (tester) async {
      var fails = true;
      await pumpApp(
        tester,
        const Scaffold(
          body: RightsRequestsTile(
            workspaceId: 'ws-1',
            spaceNames: {'ws-1': 'Atelier'},
          ),
        ),
        overrides: [
          ...standardTestOverrides(),
          myRightsRequestsProvider.overrideWith(
            (ref) async => fails
                ? throw StateError('the requests cannot be read')
                : const [],
          ),
        ],
      );
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('privacy-rights-requests')));
      await _settle(tester);
      expect(find.byKey(_retry), findsOneWidget);
      expect(find.byKey(const ValueKey('rights-requests-empty')), findsNothing);

      fails = false;
      await tester.tap(find.byKey(_retry));
      await _settle(tester);
      expect(find.byKey(_retry), findsNothing);
    },
  );
}
