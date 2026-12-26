// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person meets where a function needs a second one: the one question that lists what comes along, the line of a
// business that works without a need with its two answers, and the setup that says what stays off for now.
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_missing_needs.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_needs_dialog.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_level_preview.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _mark = 'sessionPassesWithoutNeeds';

/// Classes on, passes off, and neither invoices to customers nor credit notes.
const _classes = {
  'sessions': true,
  'sessionPasses': false,
  'standaloneInvoicing': false,
  'invoiceCreditNotes': false,
};

/// Works with passes since before their needs were known, with both of them switched off.
final _marked = {..._classes, 'sessionPasses': true, _mark: true};

final _switchOn = find.byKey(const ValueKey('feature-switch-on-dialog'));

/// Opens Features for a business with [flags], in the window [size].
Future<FakeWorkspaceRepository> _open(
  WidgetTester tester,
  Map<String, bool> flags, {
  Size size = const Size(800, 24000),
  Locale? locale,
  double? textScale,
}) async {
  SharedPreferences.setMockInitialValues({});
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  await pumpApp(
    tester,
    const FeaturesScreen(),
    overrides: standardTestOverrides(workspace: workspace),
    size: size,
    locale: locale,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
  return workspace;
}

/// Presses the control [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// The switches [workspace] has stored now.
Future<Map<String, dynamic>> _stored(FakeWorkspaceRepository workspace) async =>
    (await workspace.fetchMyWorkspaces()).first.featureFlags;

void main() {
  group('switching on', () {
    testWidgets('one question lists all that comes along, and one yes switches it on', (tester) async {
      final workspace = await _open(tester, _classes);
      await _tap(tester, 'features-view-switches');
      await _tap(tester, 'feature-sessionPasses');
      expect(_switchOn, findsOneWidget);
      expect(
        find.descendant(of: _switchOn, matching: find.textContaining('This switches on 3 functions.')),
        findsOneWidget,
      );
      expect(workspace.flagWrites, isEmpty, reason: 'nothing before the yes');
      await _tap(tester, 'feature-switch-on-confirm');
      expect(workspace.flagWrites.single, {
        'sessionPasses': true,
        'standaloneInvoicing': true,
        'invoiceCreditNotes': true,
      });
      expect(find.byType(AlertDialog), findsNothing, reason: 'no second question');
    });

    testWidgets('without the yes nothing is written, and the next press asks again', (tester) async {
      final workspace = await _open(tester, _classes);
      await _tap(tester, 'features-view-switches');
      await _tap(tester, 'feature-sessionPasses');
      await _tap(tester, 'feature-switch-on-cancel');
      expect(workspace.flagWrites, isEmpty);
      await _tap(tester, 'feature-sessionPasses');
      expect(_switchOn, findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('at ${width.toInt()} px in German, with larger text, the question can be answered', (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => confirmFeaturesNeeded(
                  context,
                  features: const [WorkspaceFeature.sessionPasses, WorkspaceFeature.stockReceiving],
                  needs: const [
                    WorkspaceFeature.standaloneInvoicing,
                    WorkspaceFeature.invoiceCreditNotes,
                    WorkspaceFeature.purchases,
                    WorkspaceFeature.purchaseOrders,
                  ],
                ),
                child: const Text('ask'),
              ),
            ),
          ),
          size: Size(width, 700),
          locale: const Locale('de'),
          textScale: 1.3,
        );
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('feature-switch-on-confirm')).hitTestable(), findsOneWidget);
        expect(find.byKey(const ValueKey('feature-switch-on-cancel')).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('with everything it needs on there is no question', (tester) async {
      final workspace = await _open(tester, {..._classes, 'standaloneInvoicing': true, 'invoiceCreditNotes': true});
      await _tap(tester, 'features-view-switches');
      await _tap(tester, 'feature-sessionPasses');
      expect(workspace.flagWrites.single, {'sessionPasses': true});
    });
  });

  group('a business that works without a need', () {
    testWidgets('switches the needs on with one press, and the line goes', (tester) async {
      final workspace = await _open(tester, _marked);
      expect(find.byKey(const ValueKey('feature-missing-need-sessionPasses')), findsOneWidget);
      await _tap(tester, 'feature-missing-need-on-sessionPasses');
      expect(workspace.flagWrites.single, {'standaloneInvoicing': true, 'invoiceCreditNotes': true});
      expect(await _stored(workspace), isNot(contains(_mark)));
      expect(find.byKey(const ValueKey('feature-missing-need-sessionPasses')), findsNothing);
    });

    testWidgets('or switches the function off as well, and the line goes', (tester) async {
      final workspace = await _open(tester, _marked);
      await _tap(tester, 'feature-missing-need-off-sessionPasses');
      if (find.byKey(const ValueKey('feature-switch-off-confirm')).evaluate().isNotEmpty) {
        await _tap(tester, 'feature-switch-off-confirm');
      }
      expect(workspace.flagWrites.single, {'sessionPasses': false});
      expect(await _stored(workspace), isNot(contains(_mark)));
      expect(find.byKey(const ValueKey('feature-missing-need-sessionPasses')), findsNothing);
    });

    testWidgets('a change of something else leaves the line where it is', (tester) async {
      final workspace = await _open(tester, _marked);
      await workspace.setFeatureFlags('ws-1', const {'chat': true, _mark: false});
      expect(await _stored(workspace), containsPair(_mark, true));
    });

    testWidgets('reads it only where the person may switch', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: _marked);
      final business = (await workspace.fetchMyWorkspaces()).first;
      for (final may in [true, false]) {
        await pumpApp(
          tester,
          Scaffold(key: UniqueKey(), body: FeatureMissingNeeds(workspace: business)),
          overrides: [
            ...standardTestOverrides(workspace: workspace),
            myPermissionsProvider.overrideWithValue({if (may) WorkspacePermission.manageConfiguration}),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.byType(Card), may ? findsOneWidget : findsNothing);
      }
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('at ${width.toInt()} px in German, with larger text, both answers can be pressed', (tester) async {
        await _open(tester, _marked,
            size: Size(width, 900), locale: const Locale('de'), textScale: 1.3);
        for (final answer in ['on', 'off']) {
          final button = find.byKey(ValueKey('feature-missing-need-$answer-sessionPasses'));
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('the setup names a function that waits, and does not count it among what the business gets', (tester) async {
    // a business that sells, chooses orders and keeps no stock: its customers' own article numbers wait for the stock
    const codes = WorkspaceFeature.customerItemCodes;
    final change = planSetupLevels(
      stored: {
        for (final level in setupLevels[SetupProcess.money]!) ...level.features,
        ...requirementChain(WorkspaceFeature.salesOrders),
      },
      current: const {},
      chosen: const {},
      additions: const {'orders': true},
    );
    expect(change.waiting, {
      codes: [WorkspaceFeature.stockManagement],
    });
    expect(change.flags, containsPair('customerItemCodes', true), reason: 'its switch is stored on');
    expect(change.comesOn, isNot(contains(codes)));
    await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: SetupLevelPreview(change: change))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('setup-levels-waits-customerItemCodes')), findsOneWidget);
    await _tap(tester, 'setup-levels-details');
    expect(find.byKey(const ValueKey('setup-levels-switch-salesOrders')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-levels-switch-customerItemCodes')), findsNothing);
  });
}
