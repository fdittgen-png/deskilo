// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an owner reads about a switch that is off: the sheet of one feature says it for each of the three kinds, the list
// and the table only for one whose stored values keep applying, and the questions before a switch goes off name those.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_capability_list.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_detail_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/features_table.dart';
import 'package:deskilo/features/workspace/presentation/widgets/process_change_sheet.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/features.dart';

final _en = AppLocalizationsEn();

const _shown = 'Its pages and buttons go. What is stored is kept.';
const _refuses = 'Its pages and buttons go, and nothing new can be recorded. What is stored is kept.';
const _hours = 'The hours you stored keep applying to bookings; only the page for them goes.';

/// One feature of each kind, with what the sheet says of it.
const _kinds = {
  WorkspaceFeature.spaceQrCodes: _shown,
  WorkspaceFeature.bookForOthers: _refuses,
  WorkspaceFeature.workingHours: _hours,
};

/// A phone and a desk.
const _sizes = [Size(390, 844), Size(1440, 900)];

Finder _key(String key) => find.byKey(ValueKey(key));

/// A page with one button that opens what [open] opens.
Widget _opener(void Function(BuildContext context) open) => Scaffold(
      body: Builder(
        builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open')),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in _sizes) {
    final wide = size.width.round();

    for (final MapEntry(key: feature, value: sentence) in _kinds.entries) {
      for (final on in [true, false]) {
        testWidgets('the sheet of ${feature.name}, ${on ? 'on' : 'off'}, says what off means at $wide', (tester) async {
          await pumpApp(
            tester,
            _opener(
              (context) => showFeatureDetailSheet(
                context,
                feature: feature,
                raw: on ? {feature} : const {},
                onChange: (_) {},
              ),
            ),
            size: size,
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(find.text('When it is off'), findsOneWidget);
          expect(tester.widget<Text>(_key('feature-detail-when-off')).data, sentence);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('customers\' own codes wait for the stock, which their page names, at $wide', (tester) async {
      const codes = WorkspaceFeature.customerItemCodes;
      const stock = WorkspaceFeature.stockManagement;
      final without = {codes, ...requirementChain(codes)}..remove(stock);
      for (final (raw, why) in [
        (without, 'held-back'),
        ({...without, stock, ...requirementChain(stock)}, 'on'),
      ]) {
        await pumpApp(
          tester,
          _opener((context) => showFeatureDetailSheet(context, feature: codes, raw: raw, onChange: (_) {})),
          size: size,
        );
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400)); // the sheet is up
        expect(_key('feature-detail-why-$why'), findsOneWidget);
        expect(
          find.text(_en.featureDetailHeldBack(_en.featureStockManagementTitle)),
          why == 'on' ? findsNothing : findsOneWidget,
        );
        expect(_key('feature-detail-requires-stockManagement'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the list says it only for a feature that is off and keeps applying at $wide', (tester) async {
      Future<void> pump(Set<WorkspaceFeature> raw) => pumpApp(
            tester,
            Scaffold(
              body: FeatureCapabilityList(
                rows: [for (final f in _kinds.keys) featureManifest[f]!],
                raw: raw,
                showHint: false,
                onChanged: (_, {required value}) {},
              ),
            ),
            size: size,
            overrides: standardTestOverrides(),
          );
      await pump(const {});
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(_key('feature-kept-workingHours')).data, _hours);
      expect(find.text(_shown), findsNothing);
      expect(find.text(_refuses), findsNothing);

      await pump(_kinds.keys.toSet());
      await tester.pumpAndSettle();
      expect(find.text(_hours), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the table says it only for a feature that is off and keeps applying at $wide', (tester) async {
      Future<void> pump(WorkspaceFeature feature, {required bool on}) => pumpApp(
            tester,
            Scaffold(
              body: FeaturesTable(
                key: ValueKey('${feature.name}-$on'),
                raw: on ? {feature} : const {},
                country: 'DE',
                query: switch (feature) {
                  WorkspaceFeature.workingHours => 'Working hours',
                  _ => 'QR codes',
                },
                onChanged: (_, {required value}) {},
              ),
            ),
            size: size,
            overrides: standardTestOverrides(),
          );
      await pump(WorkspaceFeature.workingHours, on: false);
      await tester.pumpAndSettle();
      expect(find.text(_hours), findsOneWidget);
      await pump(WorkspaceFeature.workingHours, on: true);
      await tester.pumpAndSettle();
      expect(find.text(_hours), findsNothing);
      await pump(WorkspaceFeature.spaceQrCodes, on: false);
      await tester.pumpAndSettle();
      expect(find.text(_shown), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the sheet before several go off names what keeps applying at $wide', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace(
        featureFlags: {'workingHours': true, 'publicHolidays': true, 'capacityKpi': true},
      );
      await pumpApp(
        tester,
        _opener(
          (context) => showProcessChangeSheet(
            context,
            processKey: 'spaceManagement',
            subprocessKeys: const ['availability'],
            activate: false,
          ),
        ),
        size: size,
        overrides: standardTestOverrides(workspace: workspace),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      Finder inRow(String feature, Finder what) =>
          find.descendant(of: _key('process-change-$feature'), matching: what);
      expect(inRow('workingHours', find.text(_hours)), findsOneWidget);
      expect(inRow('publicHolidays', find.textContaining('stay closed days')), findsOneWidget);
      expect(tester.widget<ListTile>(_key('process-change-capacityKpi')).subtitle, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the question before one goes off names it, and what waits for it, when the stored values keep applying',
      (tester) async {
    await pumpFeatures(tester, featureFlags: {'vatManagement': true, 'vatDeclarations': true, 'vatRateHistory': true});
    final row = _key('feature-vatManagement');
    await tester.ensureVisible(row);
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    final dialog = _key('feature-switch-off-dialog');
    Finder says(String sentence) => find.descendant(of: dialog, matching: find.text(sentence));
    expect(
      says('The VAT rates you stored keep applying to every invoice; only the pages for rates and returns go.'),
      findsOneWidget,
    );
    expect(
      says('A new value you stored for a rate still applies from its date; only the editor of these values goes.'),
      findsOneWidget,
    );
    expect(says(_refuses), findsNothing);
  });
}
