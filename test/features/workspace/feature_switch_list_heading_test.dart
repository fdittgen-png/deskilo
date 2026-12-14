// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5061 -- the Stock settings page's feature switches carry no surface heading: the stock's features sit on the Money
// surface, and its "My finances" heading and hint read as the stock page's own. The page's own section names them.
// The Features screen keeps its surface headings.
import 'package:deskilo/features/stock/presentation/stock_settings_screen.dart' show stockSettingsFeatures;
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_capability_list.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_switch_list.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Test Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'GOODCODE22',
);

void main() {
  testWidgets('the Features screen\'s list heads the stock features with their surface', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: FeatureCapabilityList(
          rows: [for (final f in stockSettingsFeatures) featureManifest[f]!],
          raw: const {WorkspaceFeature.stockManagement},
          showHint: false,
          onChanged: (_, {required value}) {},
        ),
      ),
      overrides: standardTestOverrides(),
    );
    expect(find.text(_en.featureSurfaceMoneyHint), findsOneWidget);
  });

  testWidgets('the Stock settings\' switches are listed without the Money surface\'s heading', (tester) async {
    await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: FeatureSwitchList(features: stockSettingsFeatures))),
      overrides: [...standardTestOverrides(), currentWorkspaceProvider.overrideWith((ref) async => _workspace)],
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('feature-tile-stockManagement')), findsOneWidget);
    expect(find.text(_en.featureSurfaceMoneyHint), findsNothing);
  });
}
