// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4876 -- switching and finding a feature: switching off a feature that
// switched-on features need names them first, and a feature's card opens the
// switches table on that feature.
import 'dart:async';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_names.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_switch_flow.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_switch_off_question.dart';
import 'package:deskilo/features/workspace/presentation/widgets/features_table.dart';
import 'package:deskilo/features/workspace/presentation/widgets/process_change_sheet.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/in_memory_feature_records.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/features.dart';

/// Opens the switches of a business where [on] is on and [records] says what is kept.
Future<FakeWorkspaceRepository> _open(
  WidgetTester tester,
  Set<WorkspaceFeature> on, {
  required InMemoryFeatureRecords records,
  Size size = const Size(1440, 900),
  double textScale = 1,
  bool settles = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final flags = {for (final f in on) f.dbKey: true};
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  final business = (await workspace.fetchMyWorkspaces()).first;
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => switchWorkspaceFeature(
            context,
            ref,
            workspace: business,
            feature: on.first,
            value: false,
          ),
          child: const Text('press'),
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(workspace: workspace, featureRecords: records),
      // a server that knows the needs of a function
      currentWorkspaceSchemaProvider.overrideWithValue(featureNeedsSince),
    ],
    size: size,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('press'));
  settles ? await tester.pumpAndSettle() : await tester.pump();
  return workspace;
}

/// Presses [target] and waits until the page is still.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Classes, passes and what passes need.
const _classes = {
  WorkspaceFeature.sessions,
  WorkspaceFeature.services,
  WorkspaceFeature.sessionPasses,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.invoiceCreditNotes,
};

final _question = find.byKey(const ValueKey('feature-switch-off-dialog'));

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the number of kept records is said, at ${width.toInt()} with larger text', (tester) async {
      final workspace = await _open(
        tester,
        _classes,
        records: InMemoryFeatureRecords({WorkspaceFeature.sessions: 34, WorkspaceFeature.sessionPasses: 1}),
        size: Size(width, 800),
        textScale: 1.3,
      );
      expect(_question, findsOneWidget);
      expect(find.text('Stays stored'), findsOneWidget);
      expect(find.textContaining(': 34 records'), findsOneWidget);
      expect(find.textContaining(': 1 record'), findsOneWidget);
      expect(find.text('All of it is there again when you switch it on.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // a sheet stands at the bottom of a phone, a dialog in the middle of a wider window
      final atBottom = tester.getBottomLeft(_question).dy >= 790;
      expect(atBottom, width < 600);

      await _tap(tester, find.byKey(const ValueKey('feature-switch-off-cancel')));
      expect(workspace.flagWrites, isEmpty, reason: 'Cancel changes nothing');
      await _tap(tester, find.text('press'));
      await _tap(tester, find.byKey(const ValueKey('feature-switch-off-confirm')));
      expect(workspace.flagWrites.single, {'sessions': false});
    });
  }

  testWidgets('nothing goes and nothing is kept: no question', (tester) async {
    final workspace = await _open(tester, {WorkspaceFeature.salesOrders}, records: InMemoryFeatureRecords());
    expect(_question, findsNothing);
    expect(workspace.flagWrites.single, {'salesOrders': false});
  });

  testWidgets('a function without records of its own is not asked about', (tester) async {
    final records = InMemoryFeatureRecords();
    final workspace = await _open(tester, {WorkspaceFeature.pdfExport}, records: records);
    expect(records.asked, isEmpty);
    expect(workspace.flagWrites.single, {'pdfExport': false});
  });

  testWidgets('records nobody counts are named without a number', (tester) async {
    final records = InMemoryFeatureRecords();
    final workspace = await _open(tester, {WorkspaceFeature.clientRecords}, records: records);
    final name = featureName(tester.element(_question).l10n, WorkspaceFeature.clientRecords);
    expect(find.text('$name: what was recorded stays stored'), findsOneWidget);
    expect(records.asked, isEmpty, reason: 'the server is not asked for them');
    await _tap(tester, find.byKey(const ValueKey('feature-switch-off-confirm')));
    expect(workspace.flagWrites.single, {'clientRecords': false});
  });

  testWidgets('a part of the business switched off says it in the same sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'services': true, 'sessions': true});
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showProcessChangeSheet(
              context,
              processKey: 'membershipCommerce',
              subprocessKeys: const ['pricing'],
              activate: false,
            ),
            child: const Text('press'),
          ),
        ),
      ),
      overrides: standardTestOverrides(
        workspace: workspace,
        featureRecords: InMemoryFeatureRecords({WorkspaceFeature.sessions: 34, WorkspaceFeature.services: 2}),
      ),
      size: const Size(390, 1600),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('press'));
    final keep = find.byKey(const ValueKey('process-change-keep'));
    if (keep.evaluate().isNotEmpty) await _tap(tester, keep);
    expect(find.text('Stays stored'), findsOneWidget);
    expect(find.textContaining(': 34 records'), findsOneWidget);
    expect(find.textContaining(': 2 records'), findsOneWidget);
    expect(find.byKey(const ValueKey('feature-switch-off-dialog')), findsNothing, reason: 'one question for all');
  });

  testWidgets('the question closed without an answer is a no', (tester) async {
    bool? answer;
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await confirmFeatureOff(
              context,
              feature: WorkspaceFeature.sessions,
              waiting: const [],
              records: const {WorkspaceFeature.sessions: 1},
            ),
            child: const Text('press'),
          ),
        ),
      ),
      size: const Size(1440, 900),
    );
    await _tap(tester, find.text('press'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });

  testWidgets('the read fails: the question comes and says so', (tester) async {
    final records = InMemoryFeatureRecords()..instead = () async => throw StateError('no answer');
    final workspace = await _open(tester, {WorkspaceFeature.salesOrders}, records: records);
    expect(find.text('What was recorded stays stored. How much could not be read.'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('feature-switch-off-confirm')));
    expect(workspace.flagWrites.single, {'salesOrders': false});
  });

  testWidgets('the read never ends: the question comes after two seconds', (tester) async {
    final records = InMemoryFeatureRecords()..instead = () => Completer<Map<WorkspaceFeature, int>>().future;
    await _open(tester, _classes, records: records, settles: false);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(_question, findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('What was recorded stays stored. How much could not be read.'), findsOneWidget);
  });

  testWidgets('a function that goes because it also needs this one is named', (tester) async {
    await _open(
      tester,
      {WorkspaceFeature.invoiceCreditNotes, ..._classes},
      records: InMemoryFeatureRecords({WorkspaceFeature.sessionPasses: 5}),
    );
    final l10n = tester.element(_question).l10n;
    final passes = featureName(l10n, WorkspaceFeature.sessionPasses);
    expect(find.text('Goes with it: $passes'), findsOneWidget);
    expect(find.text('$passes: 5 records'), findsOneWidget);
  });

  testWidgets(
    'switching off a feature others need names them, and Cancel writes nothing',
    (tester) async {
      final workspace = await pumpFeatures(tester);
      final writes = workspace.flagWrites.length;

      await _tap(tester, find.text('Statement and balance'));

      final dialog = find.byKey(const ValueKey('feature-switch-off-dialog'));
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining('Goes with it: '),
        ),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const ValueKey('feature-switch-off-cancel')));
      expect(
        workspace.flagWrites.length,
        writes,
        reason: 'nothing is switched off',
      );

      await _tap(tester, find.text('Statement and balance'));
      await _tap(tester, find.byKey(const ValueKey('feature-switch-off-confirm')));
      expect(workspace.flagWrites.last, {'moneyTab': false});
    },
  );

  testWidgets(
    'every row holds its switch without a mouse, named after its feature',
    (tester) async {
      final semantics = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues({});
      final asked = <(WorkspaceFeature, bool)>[];
      await pumpApp(
        tester,
        Scaffold(
          body: FeaturesTable(
            raw: const {WorkspaceFeature.accessorySupplements},
            country: 'FR',
            query: 'Accessory supplements',
            onChanged: (f, {required value}) => asked.add((f, value)),
          ),
        ),
        size: const Size(1440, 900),
      );
      await tester.pumpAndSettle();

      final control = find.byKey(
        const ValueKey('features-table-switch-accessorySupplements'),
      );
      expect(tester.widget<Switch>(control).value, isTrue);
      expect(
        tester.getSemantics(control),
        isSemantics(
          label: 'Accessory supplements',
          hasToggledState: true,
          isToggled: true,
        ),
      );
      expect(
        find.byTooltip('More actions for Accessory supplements'),
        findsOneWidget,
      );
      await tester.tap(control);
      expect(asked, [(WorkspaceFeature.accessorySupplements, false)]);
      semantics.dispose();
    },
  );

  testWidgets(
    'the table opens on the feature a card names, its filter showing it',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpApp(
        tester,
        Scaffold(
          body: FeaturesTable(
            raw: const {WorkspaceFeature.accessorySupplements},
            country: 'FR',
            query: 'Accessory supplements',
            onChanged: (_, {required value}) {},
          ),
        ),
        size: const Size(1440, 900),
      );
      await tester.pumpAndSettle();

      expect(
        find
                .byKey(const ValueKey('features-card-accessorySupplements'))
                .evaluate()
                .isNotEmpty ||
            find.text('Accessory supplements').evaluate().length >= 2,
        isTrue,
        reason: 'the row and the filter both name it',
      );
      expect(
        find.text('Admins can block seats'),
        findsNothing,
        reason: 'only the feature is listed',
      );
    },
  );
}
