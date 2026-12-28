// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #916 — importing a workspace XML previews first, applies configuration
// before the plan, and maps each refusal to its own message.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/files/file_drop_backend.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/plan/domain/accessory.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_identity_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_import.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';
import 'package:deskilo/features/workspace/presentation/widgets/configuration_left_list.dart';
import 'package:deskilo/features/workspace/providers/workspace_import_providers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_file_drop.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/workspace_settings_groups.dart';

/// Import boundary fake (fakes over mocks): records calls, optionally
/// throws. Own class here — the shared helpers stay untouched (#165).
class RecordingImportRepository implements WorkspaceImportRepository {
  final calls = <(String workspaceId, WorkspaceXmlData data)>[];

  /// When set, [importFloorPlan] throws it instead of recording.
  Exception? error;

  @override
  Future<void> importFloorPlan(String workspaceId, WorkspaceXmlData data) async {
    final e = error;
    if (e != null) throw e;
    calls.add((workspaceId, data));
  }

  /// #916 — the configuration trees handed to [importConfiguration].
  final List<Map<String, Object?>> configurations = [];

  /// What [exportConfiguration] answers.
  Map<String, Object?> exported = const {'workspace': {}, 'tables': {}};

  @override
  Future<Map<String, Object?>> exportConfiguration(String workspaceId) async =>
      exported;

  /// #4028 — what [importConfiguration] answers it left out.
  List<ConfigurationRefusal> refused = const [];

  /// What [previewConfiguration] answers; null as a server that does not know the question.
  List<ConfigurationRefusal>? previewed = const [];

  @override
  Future<List<ConfigurationRefusal>> previewConfiguration(
      String workspaceId, Map<String, Object?> configuration) async =>
      previewed ?? (throw Exception('unknown function'));

  @override
  Future<List<ConfigurationRefusal>> importConfiguration(
      String workspaceId, Map<String, Object?> configuration) async {
    configurations.add(configuration);
    return refused;
  }
}

/// Counts [fetchLevels] so the test can assert the import invalidated the
/// floor-plan chain (a cached keepAlive provider would never refetch).
class CountingFloorPlanRepository extends FakeFloorPlanRepository {
  int fetchLevelsCalls = 0;

  @override
  Future<List<Level>> fetchLevels(String workspaceId) {
    fetchLevelsCalls++;
    return super.fetchLevels(workspaceId);
  }
}

/// A valid exported file: FR settings (differing from the seeded ws-1 so
/// the apply is observable), one level, one office, one desk, two seats.
String importableXml({Map<String, Object?>? configuration}) {
  const workspace = Workspace(
    id: 'ws-import',
    name: 'Imported Space',
    countryCode: 'FR',
    currencyCode: 'EUR',
    timezone: 'Europe/Paris',
    inviteCode: 'IRRELEVANT1',
    featureFlags: {'adminSeatBlocking': true},
    paymentInstructions: {'iban': 'FR76 1234', 'reference': 'DesKilo ref'},
  );
  const level = Level(
    id: 'level-x',
    workspaceId: 'ws-import',
    name: 'First floor',
    sortOrder: 0,
  );
  const office = Office(
    id: 'office-x',
    workspaceId: 'ws-import',
    levelId: 'level-x',
    name: 'Quiet room',
    color: 1,
    bookableAsWhole: false,
    rect: GridRect(x: 0, y: 0, w: 30, h: 20),
  );
  const desk = Desk(
    id: 'desk-x',
    workspaceId: 'ws-import',
    officeId: 'office-x',
    name: 'Long desk',
    rect: GridRect(x: 2, y: 2, w: 14, h: 4),
  );
  const seats = [
    Seat(
      id: 'seat-x1',
      workspaceId: 'ws-import',
      deskId: 'desk-x',
      name: 'B1',
      x: 2,
      y: 2,
      orientation: SeatOrientation.n,
      chair: 'standard',
      amenities: ['monitor'],
    ),
    Seat(
      id: 'seat-x2',
      workspaceId: 'ws-import',
      deskId: 'desk-x',
      name: 'B2',
      x: 8,
      y: 2,
      orientation: SeatOrientation.n,
      chair: '',
      amenities: [],
    ),
  ];
  // v2 (#180): a two-entry catalog (one inactive) with B1 carrying the
  // Monitor, so the preview's accessory count and the repo payload are
  // observable.
  const accessories = [
    Accessory(
      id: 'accessory-x1',
      workspaceId: 'ws-import',
      name: 'Monitor',
      supplementCents: 100,
      active: true,
      sortOrder: 0,
    ),
    Accessory(
      id: 'accessory-x2',
      workspaceId: 'ws-import',
      name: 'Docking station',
      supplementCents: 50,
      active: false,
      sortOrder: 1,
    ),
  ];
  return buildWorkspaceXml(
    workspace: workspace,
    levels: [
      (
        level: level,
        plan: FloorPlan(
          levelId: level.id,
          offices: [office],
          desks: [desk],
          seats: seats,
        ),
      ),
    ],
    accessories: accessories,
    seatAccessories: const {
      'seat-x1': {'accessory-x1'},
    },
    configuration: configuration,
  );
}

/// #916 — a configuration tree as the server would answer it.
const Map<String, Object?> kTestConfiguration = {
  'workspace': {'vat_regime': 'not_subject', 'city': 'Pézenas'},
  'tables': {
    'fee_bands': [
      {'from_pct': 0, 'to_pct': 100, 'fee_cents': 10000, 'overage_fee_cents': 0},
    ],
  },
};

XFile xmlFile(String content) => XFile.fromData(
      utf8.encode(content),
      mimeType: 'application/xml',
      name: 'deskilo-imported-space.xml',
    );

/// #3713 -- a server that writes an import's settings whole: it records the one change it was sent.
class _WholeImport extends FakeWorkspaceRepository {
  _WholeImport() : super.withWorkspace();
  final List<ImportedSettings> imports = [];

  @override
  Future<bool> importSettingsWhole(String workspaceId, ImportedSettings settings) async {
    imports.add(settings);
    return true;
  }
}

Future<void> pumpWorkspaceSettings(
  WidgetTester tester, {
  required FilePicker picker,
  required RecordingImportRepository importRepository,
  required FakeWorkspaceRepository workspaceRepository,
  required CountingFloorPlanRepository floorPlan,
  FakeLocalSetupRepository? localSetup,
  List<Override> extraOverrides = const [],
}) async {
  // The settings form outgrew the 800×600 test viewport long ago (#155);
  // the import tile sits below the export tile, keep the form built.
  // 2600→3200 (2026-09-16): #1294 put the new-member defaults above the
  // import tile, and this list builds lazily — a tile outside the build
  // range is not "invisible", it does not exist, and the finder matches
  // nothing at all.
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: workspaceRepository,
          floorPlan: floorPlan,
          localSetup: localSetup,
        ),
        filePickerProvider.overrideWithValue(picker),
        ...extraOverrides,
        workspaceImportRepositoryProvider.overrideWithValue(importRepository),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.settings_outlined));
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  await tester.tap(find.text('Workspace'));
  await tester.pumpAndSettle();
  await openWorkspaceSettingsGroups(tester, ids: const ['tools']);
}

Future<void> tapImportTile(WidgetTester tester) async {
  final tile = find.byKey(const Key('workspaceSettingsImportXml'));
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

/// Confirms the import preview and lets the import run.
Future<void> confirmImport(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('workspaceXmlImportConfirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'pick → preview counts → confirm applies the plan via the repo, the '
      'settings via the existing writers, and refreshes the floor-plan '
      'providers (#165)', (tester) async {
    final importRepository = RecordingImportRepository();
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    final floorPlan = CountingFloorPlanRepository()..seedSmallPlan();
    final requestedTypeGroups = <XTypeGroup>[];
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async {
        requestedTypeGroups.add(typeGroup);
        return xmlFile(importableXml());
      },
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: floorPlan,
    );
    final container =
        ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await container.read(levelsProvider.future);
    final levelFetchesBefore = floorPlan.fetchLevelsCalls;

    await tapImportTile(tester);

    // The picker was filtered to XML files.
    expect(requestedTypeGroups.single.extensions, ['xml']);

    // Preview dialog: counts (incl. the v2 accessory catalog, #180) +
    // destructive warning, nothing applied yet.
    expect(find.text('Replace floor plan?'), findsOneWidget);
    expect(
      find.text('Levels: 1 · Offices: 1 · Desks: 1 · Seats: 2'),
      findsOneWidget,
    );
    expect(find.text('Accessories: 2'), findsOneWidget);
    expect(importRepository.calls, isEmpty);

    await confirmImport(tester);

    // Floor plan went through the transactional RPC boundary...
    final (workspaceId, data) = importRepository.calls.single;
    expect(workspaceId, 'ws-1');
    expect(data.levels.single.name, 'First floor');
    expect(data.levels.single.offices.single.desks.single.seats, hasLength(2));
    // ...carrying the accessory catalog and B1's by-name reference (#180)...
    expect(
      data.accessories.map((a) => a.name),
      ['Monitor', 'Docking station'],
    );
    expect(
      data.levels.single.offices.single.desks.single.seats.first
          .accessoryNames,
      ['Monitor'],
    );

    // ...settings through the EXISTING owner writers (#153/#155/#146)...
    expect(
      workspaceRepository.lastLocaleUpdate,
      ['ws-1', 'FR', 'EUR', 'Europe/Paris'],
    );
    expect(workspaceRepository.lastPaymentInstructions?.iban, 'FR76 1234');
    expect(
      workspaceRepository.lastPaymentInstructions?.reference,
      'DesKilo ref',
    );
    expect(
      workspaceRepository.workspaces.single.featureFlags['adminSeatBlocking'],
      true,
    );

    // ...and the floor-plan chain was invalidated: a fresh read refetches
    // instead of serving the keepAlive cache.
    expect(find.text('Workspace imported.'), findsOneWidget);
    await container.read(levelsProvider.future);
    expect(floorPlan.fetchLevelsCalls, greaterThan(levelFetchesBefore));
  });

  testWidgets('#2868 — the <profile> of an imported workspace file becomes '
      "the space's setup answers, saved against the version read", (
    tester,
  ) async {
    final local = FakeLocalSetupRepository();
    await local.saveSetupJourney(
      'ws-1',
      answers: const SetupAnswers({'organised'}),
      levels: const {},
      expectedVersion: null,
      requestId: 'earlier',
    );
    final xml = importableXml().replaceFirst(
      '</deskilo-workspace>',
      '  <setup>\n'
          '    <profile>\n'
          '      <answer question="issue_invoices" value="true"/>\n'
          '      <answer question="organised" value="false"/>\n'
          '      <answer question="retired_question" value="true"/>\n'
          '      <level of="money" value="invoices"/>\n'
          '      <level of="catering" value="full"/>\n'
          '    </profile>\n'
          '  </setup>\n'
          '</deskilo-workspace>',
    );
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async => xmlFile(xml),
      importRepository: RecordingImportRepository(),
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
      localSetup: local,
    );
    await tapImportTile(tester);
    await confirmImport(tester);

    expect(find.text('Workspace imported.'), findsOneWidget);
    final journey = (await local.setupJourney('ws-1'))!;
    expect(journey.version, 2, reason: 'one save, against version 1');
    expect(journey.answers, const SetupAnswers({'issue_invoices'}));
    expect(journey.levels, {SetupProcess.money: 'invoices'});
  });

  testWidgets('#3713 -- on a server that writes them whole, the settings, the features and the profile go as one '
      'change, and nothing is written apart', (tester) async {
    final local = FakeLocalSetupRepository();
    final workspace = _WholeImport();
    final xml = importableXml().replaceFirst(
      '</deskilo-workspace>',
      '  <setup>\n    <profile>\n      <answer question="issue_invoices" value="true"/>\n    </profile>\n  </setup>\n'
          '</deskilo-workspace>',
    );
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async => xmlFile(xml),
      importRepository: RecordingImportRepository(),
      workspaceRepository: workspace,
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
      localSetup: local,
    );
    await tapImportTile(tester);
    await confirmImport(tester);

    expect(find.text('Workspace imported.'), findsOneWidget);
    final sent = workspace.imports.single;
    expect((sent.countryCode, sent.currencyCode, sent.timezone), ('FR', 'EUR', 'Europe/Paris'));
    expect(sent.profile?.answers, const SetupAnswers({'issue_invoices'}));
    expect(await local.setupJourney('ws-1'), isNull, reason: 'the journey went with the settings, not saved apart');
    expect(workspace.flagWrites, isEmpty, reason: 'no feature written apart');
  });

  testWidgets('cancelling the preview applies nothing', (tester) async {
    final importRepository = RecordingImportRepository();
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async => xmlFile(importableXml()),
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
    );

    await tapImportTile(tester);
    await tester.tap(find.byKey(const Key('workspaceXmlImportCancel')));
    await tester.pumpAndSettle();

    expect(importRepository.calls, isEmpty);
    expect(workspaceRepository.lastLocaleUpdate, isNull);
    expect(find.text('Workspace imported.'), findsNothing);
  });

  testWidgets('an unparseable file shows the mapped message and never '
      'reaches the preview (#165)', (tester) async {
    final importRepository = RecordingImportRepository();
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async => xmlFile('this is not xml <<<'),
      importRepository: importRepository,
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
    );

    await tapImportTile(tester);

    expect(find.text('The file is not readable XML.'), findsOneWidget);
    expect(find.text('Replace floor plan?'), findsNothing);
    expect(importRepository.calls, isEmpty);
  });

  testWidgets('a newer schema version maps to its own message',
      (tester) async {
    final importRepository = RecordingImportRepository();
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async =>
          xmlFile('<deskilo-workspace version="99"></deskilo-workspace>'),
      importRepository: importRepository,
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
    );

    await tapImportTile(tester);

    expect(
      find.text('The file was exported by a newer version of DesKilo and '
          'cannot be imported.'),
      findsOneWidget,
    );
    expect(importRepository.calls, isEmpty);
  });

  testWidgets("the RPC's reservation guard maps to its own clear message "
      'and skips the settings writers (#165)', (tester) async {
    final importRepository = RecordingImportRepository()
      ..error = const PostgrestException(message: kWorkspaceHasReservationsError);
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async => xmlFile(importableXml()),
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
    );

    await tapImportTile(tester);
    await confirmImport(tester);

    expect(
      find.text('This workspace already has reservations, so its floor plan '
          'cannot be replaced. Imports are only possible before the first '
          'booking.'),
      findsOneWidget,
    );
    // Plan-first ordering: the refused RPC left the settings untouched.
    expect(workspaceRepository.lastLocaleUpdate, isNull);
    expect(workspaceRepository.lastPaymentInstructions, isNull);
  });

  testWidgets(
      '#916 — a v3 file: the configuration is applied BEFORE the plan, and '
      'the preview counts it', (tester) async {
    final importRepository = RecordingImportRepository();
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    final floorPlan = CountingFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async =>
          xmlFile(importableXml(configuration: kTestConfiguration)),
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: floorPlan,
    );
    await tapImportTile(tester);

    expect(find.textContaining('Configuration: 2 settings, 1 row in 1 table'),
        findsOneWidget);
    await confirmImport(tester);

    expect(importRepository.configurations, [kTestConfiguration]);
    expect(importRepository.calls, hasLength(1), reason: 'then the plan');
    expect(find.text('Workspace imported.'), findsOneWidget);
  });

  testWidgets(
      '#4028 — a restore (the importer\'s mirror) of a file from another '
      'currency and country: what it left out is said in a dialog that stays '
      'until it is read', (tester) async {
    final importRepository = RecordingImportRepository()
      ..refused = const [
        ConfigurationRefusal(
            entity: 'tariffs',
            code: ConfigurationRefusalCode.currency,
            source: 'EUR',
            target: 'GBP'),
        ConfigurationRefusal(
            entity: 'services',
            code: ConfigurationRefusalCode.currency,
            source: 'EUR',
            target: 'GBP'),
        ConfigurationRefusal(
            entity: 'vat',
            code: ConfigurationRefusalCode.country,
            source: 'FR',
            target: 'IT'),
      ];
    final floorPlan = CountingFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async =>
          xmlFile(importableXml(configuration: kTestConfiguration)),
      importRepository: importRepository,
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: floorPlan,
    );
    await tapImportTile(tester);
    await confirmImport(tester);

    expect(find.byKey(const Key('configurationRefusals')), findsOneWidget);
    expect(
        find.text('Prices were not applied: this file is in EUR and this '
            'business counts in GBP.'),
        findsOneWidget,
        reason: 'two priced entities, one sentence');
    expect(
        find.text('Tax rates were not applied: this file is from France and '
            'this business is in Italy.'),
        findsOneWidget);
    expect(find.byKey(const Key('configurationRefusalsOk')), findsOneWidget,
        reason: 'it stays until it is read');
    expect(importRepository.configurations, [kTestConfiguration]);
  });

  testWidgets(
      '#916 — a space with reservations: the configuration lands, the plan '
      'is kept, and the message says exactly that', (tester) async {
    final importRepository = RecordingImportRepository()
      ..error = const PostgrestException(
          message: kWorkspaceHasReservationsError);
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    final floorPlan = CountingFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async =>
          xmlFile(importableXml(configuration: kTestConfiguration)),
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: floorPlan,
    );
    await tapImportTile(tester);
    await confirmImport(tester);

    expect(importRepository.configurations, [kTestConfiguration]);
    expect(
        find.textContaining('The configuration was applied. The floor plan '
            'was kept'),
        findsOneWidget);
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
  });

  for (final previewed in [
    const [ConfigurationRefusal(entity: 'customer_groups', code: ConfigurationRefusalCode.clash, name: 'Regulars')],
    null,
  ]) {
    testWidgets(
        previewed == null
            ? 'a server that cannot say what stays out holds the restore back in nothing'
            : 'what the file would leave out is said before anything is changed', (tester) async {
      final importRepository = RecordingImportRepository()..previewed = previewed;
      await pumpWorkspaceSettings(
        tester,
        picker: (_) async => xmlFile(importableXml(configuration: kTestConfiguration)),
        importRepository: importRepository,
        workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
        floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
      );
      await tapImportTile(tester);
      expect(find.byType(ConfigurationLeftList), previewed == null ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('restore-preview-left')), previewed == null ? findsNothing : findsOneWidget);
      expect(find.textContaining('Regulars'), previewed == null ? findsNothing : findsOneWidget);
      expect(find.byKey(const Key('workspaceXmlImportConfirm')), findsOneWidget,
          reason: 'a server that does not answer holds nothing back');
      expect(importRepository.configurations, isEmpty);
      await tester.tap(find.byKey(const Key('workspaceXmlImportCancel')));
      await tester.pumpAndSettle();
    });
  }

  // #2331 — the configuration transfer is not a hidden prerequisite: a
  // space that has it off is ASKED, never silently skipped.
  group('#2331 — a space with the configuration transfer off', () {
    Future<(RecordingImportRepository, FakeWorkspaceRepository)> pumpOff(
        WidgetTester tester) async {
      final importRepository = RecordingImportRepository();
      final workspaceRepository = FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'configurationTransfer': false});
      // Like a prepared workspace file, this one states the switch — OFF —
      // among its own flags.
      final file = importableXml(configuration: kTestConfiguration)
          .replaceFirst('<feature key="adminSeatBlocking" enabled="true"/>',
              '<feature key="adminSeatBlocking" enabled="true"/>'
                  '<feature key="configurationTransfer" enabled="false"/>');
      expect(parseWorkspaceXml(file).settings.featureFlags,
          containsPair('configurationTransfer', false));
      await pumpWorkspaceSettings(
        tester,
        picker: (_) async => xmlFile(file),
        importRepository: importRepository,
        workspaceRepository: workspaceRepository,
        floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
      );
      await tapImportTile(tester);
      return (importRepository, workspaceRepository);
    }

    testWidgets('is asked first; switching it on applies the configuration '
        'and the file\'s own flags do not switch it back off',
        (tester) async {
      final (importRepository, workspaceRepository) = await pumpOff(tester);
      expect(find.text('This file carries a configuration'), findsOneWidget);
      expect(find.text('Replace floor plan?'), findsNothing,
          reason: 'asked before the preview, nothing applied yet');
      expect(importRepository.configurations, isEmpty);

      await tester.tap(find.byKey(const Key('configurationTransferSwitchOn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Configuration: 2 settings, 1 row in 1 table'),
          findsOneWidget);
      await confirmImport(tester);

      expect(importRepository.configurations, [kTestConfiguration]);
      expect(importRepository.calls, hasLength(1));
      expect(
          workspaceRepository.workspaces.single
              .featureFlags['configurationTransfer'],
          isTrue);
      expect(find.text('Workspace imported.'), findsOneWidget);
    });

    testWidgets('importing without it says so in the preview and applies '
        'the rest', (tester) async {
      final (importRepository, workspaceRepository) = await pumpOff(tester);
      await tester.tap(find.byKey(const Key('configurationTransferSkip')));
      await tester.pumpAndSettle();
      expect(find.text('Configuration: not applied.'), findsOneWidget);
      await confirmImport(tester);

      expect(importRepository.configurations, isEmpty);
      expect(importRepository.calls, hasLength(1));
      expect(
          workspaceRepository.workspaces.single
              .featureFlags['configurationTransfer'],
          isNot(isTrue));
    });

    testWidgets('cancelling applies nothing', (tester) async {
      final (importRepository, workspaceRepository) = await pumpOff(tester);
      await tester.tap(find.byKey(const Key('configurationTransferCancel')));
      await tester.pumpAndSettle();
      expect(find.text('Replace floor plan?'), findsNothing);
      expect(importRepository.configurations, isEmpty);
      expect(importRepository.calls, isEmpty);
      expect(workspaceRepository.lastLocaleUpdate, isNull);
    });
  });

  testWidgets('#916 — a v2 file (no configuration) imports as before',
      (tester) async {
    final importRepository = RecordingImportRepository();
    final workspaceRepository = FakeWorkspaceRepository.withWorkspace();
    final floorPlan = CountingFloorPlanRepository()..seedSmallPlan();
    await pumpWorkspaceSettings(
      tester,
      picker: (_) async => xmlFile(importableXml()),
      importRepository: importRepository,
      workspaceRepository: workspaceRepository,
      floorPlan: floorPlan,
    );
    await tapImportTile(tester);
    expect(find.textContaining('Configuration:'), findsNothing);
    await confirmImport(tester);
    expect(importRepository.configurations, isEmpty);
    expect(importRepository.calls, hasLength(1));
  });

  // #3818 — a dropped file takes the picked file's path: the same preview
  // and destructive confirmation come first, nothing is restored before it.
  group('a dropped file', () {
    late RecordingImportRepository importRepository;
    late FakeFileDrop drop;

    setUp(() {
      importRepository = RecordingImportRepository();
      drop = FakeFileDrop();
    });

    Future<void> pumpDrop(WidgetTester tester) => pumpWorkspaceSettings(
      tester,
      // The picker is never asked: a drop brings its own file.
      picker: (group) async => fail('the picker must not open for a drop'),
      importRepository: importRepository,
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
      extraOverrides: drop.overrides(),
    );

    testWidgets('opens the confirmation and restores nothing until it is '
        'accepted', (tester) async {
      await pumpDrop(tester);
      drop.drop(
        DroppedItems([
          FakeDroppedFile('space.xml', bytes: utf8.encode(importableXml())),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Replace floor plan?'), findsOneWidget);
      expect(importRepository.calls, isEmpty);
      await confirmImport(tester);
      expect(importRepository.calls, hasLength(1));
    });

    testWidgets('and a cancelled confirmation restores nothing', (
      tester,
    ) async {
      await pumpDrop(tester);
      drop.drop(
        DroppedItems([
          FakeDroppedFile('space.xml', bytes: utf8.encode(importableXml())),
        ]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workspaceXmlImportCancel')));
      await tester.pumpAndSettle();
      expect(importRepository.calls, isEmpty);
    });

    testWidgets('of another kind is refused, no confirmation', (tester) async {
      await pumpDrop(tester);
      drop.drop(DroppedItems([FakeDroppedFile('space.png')]));
      await tester.pumpAndSettle();
      expect(find.textContaining('takes .xml'), findsOneWidget);
      expect(find.text('Replace floor plan?'), findsNothing);
      expect(importRepository.calls, isEmpty);
    });

    // #5145 — bytes that are not UTF-8 are refused in words, dropped as
    // picked, and nothing is restored.
    testWidgets('that is not UTF-8 is refused with a sentence', (tester) async {
      await pumpDrop(tester);
      drop.drop(DroppedItems([FakeDroppedFile('space.xml', bytes: _notText)]));
      await tester.pumpAndSettle();
      expect(find.text(_notTextSentence), findsOneWidget);
      expect(find.text('Replace floor plan?'), findsNothing);
      expect(importRepository.calls, isEmpty);
      expect(importRepository.configurations, isEmpty);
    });
  });

  for (final on in const [true, false]) {
    testWidgets('the colour of the file is ${on ? 'stored where the business uses one of its own' : 'left out where it uses '
        'none, and the rest of the file is taken in'}', (tester) async {
      final space = FakeWorkspaceRepository.withWorkspace(featureFlags: {'workspaceBranding': on});
      final plan = RecordingImportRepository();
      final file = importableXml().replaceFirst(' timezone=', ' brand-color="#1F3A5F" timezone=');
      expect(file, contains('brand-color'));
      await pumpWorkspaceSettings(tester,
          picker: (_) async => xmlFile(file), importRepository: plan, workspaceRepository: space,
          floorPlan: CountingFloorPlanRepository()..seedSmallPlan());
      await tapImportTile(tester);
      await confirmImport(tester);
      expect(space.brandings, on ? {'ws-1': {'seed_color': '#1F3A5F'}} : isEmpty);
      expect(plan.calls, hasLength(1), reason: 'the plan is taken in');
      expect(space.workspaces.first.countryCode, 'FR', reason: 'the settings are taken in');
      expect(space.workspaces.first.featureFlags['adminSeatBlocking'], isTrue);
    });
  }

  testWidgets('#5145 — a picked file that is not UTF-8 is refused with the '
      'same sentence, nothing restored', (tester) async {
    final importRepository = RecordingImportRepository();
    await pumpWorkspaceSettings(
      tester,
      picker: (typeGroup) async =>
          FakeDroppedFile('space.xml', bytes: _notText),
      importRepository: importRepository,
      workspaceRepository: FakeWorkspaceRepository.withWorkspace(),
      floorPlan: CountingFloorPlanRepository()..seedSmallPlan(),
    );

    await tapImportTile(tester);

    expect(find.text(_notTextSentence), findsOneWidget);
    expect(find.text('Replace floor plan?'), findsNothing);
    expect(importRepository.calls, isEmpty);
    expect(importRepository.configurations, isEmpty);
  });
}

final _notText = Uint8List.fromList([0x3c, 0xff, 0xfe, 0x00]);
const _notTextSentence =
    'The file is not text this app can read (it is not UTF-8). Nothing was '
    'changed.';
