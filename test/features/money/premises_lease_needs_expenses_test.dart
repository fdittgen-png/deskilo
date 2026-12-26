// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lease while the expenses are switched off: it is read, every change says what it needs, and is made once that is
// switched on, on the same page and with what was typed. SHEET=1 writes the page as a picture (build/sheets/lease).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/seed/demo_lease_seed.dart';
import 'package:deskilo/core/ui/adaptive/task_choice.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_sheet.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _flags = {'premisesLease': true, 'scheduledExpenses': true, 'services': true};
const _needs = 'Needs Supplies from expenses, which is switched off.';

/// The changes a running lease takes, by the key of their button.
const _changes = ['lease-edit', 'lease-term-add', 'lease-notice'];

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _onCard(String k) => _key('$k-demo-lease-premises');

/// The Demo's lease on a server that refuses a change while [workspace] has the expenses off, as `lease_actor` does.
class _LeaseServer extends FakePremisesLeaseRepository {
  _LeaseServer(this.workspace) : super(seedDemoLease(kTestNow).leases);

  final FakeWorkspaceRepository workspace;

  @override
  Future<PremisesLease> addTerm(String workspaceId, LeaseTermCommand command) async {
    if (workspace.workspaces.single.featureFlags['supplyExpenses'] != true) {
      throw StateError('suppliers are switched off in this space');
    }
    return super.addTerm(workspaceId, command);
  }
}

/// Opens the lease with the expenses on or off, for whoever holds [may]: the owner without it.
Future<({FakeWorkspaceRepository workspace, _LeaseServer leases})> _open(
  WidgetTester tester, {
  required bool expenses,
  Set<WorkspacePermission>? may,
  bool manages = true,
  Size size = const Size(390, 1400),
  Locale? locale,
  double? textScale,
}) async {
  SharedPreferences.setMockInitialValues({});
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {..._flags, 'supplyExpenses': expenses});
  final leases = _LeaseServer(workspace);
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: PremisesLeaseView(workspaceId: 'ws-1', currencyCode: 'EUR', canManage: manages),
      ),
    ),
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      premisesLeaseRepositoryProvider.overrideWithValue(leases),
      suppliersProvider.overrideWith(
        (ref, ws) async => const [Supplier(id: 'demo-supplier-landlord', number: '1', name: 'SCI Les Remparts')],
      ),
      if (may != null) myPermissionsProvider.overrideWithValue(may),
    ],
    size: size,
    locale: locale,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
  return (workspace: workspace, leases: leases);
}

/// Presses what [finder] finds.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Whether the button [finder] finds can be pressed.
bool _active(WidgetTester tester, Finder finder) => tester.widget<ButtonStyleButton>(finder).enabled;

/// Writes the page as a picture where SHEET=1 asks for one, in the app's own letters.
Future<void> _picture(WidgetTester tester, String name) async {
  if (Platform.environment['SHEET'] != '1') return;
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final image = await tester.runAsync(() => layer.toImage(Offset.zero & size));
  final bytes = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('build/sheets/lease')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    if (Platform.environment['SHEET'] != '1') return;
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    for (final (family, path) in [
      ('Roboto', '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      if (File(path).existsSync()) {
        await (FontLoader(family)..addFont(Future.value(File(path).readAsBytesSync().buffer.asByteData()))).load();
      }
    }
  });

  testWidgets('each change says what it needs, and is made after switching it on', (tester) async {
    final (:workspace, :leases) = await _open(tester, expenses: false);
    expect(find.text(_needs), findsNWidgets(2), reason: 'under the new lease, and under the changes of the one there is');
    expect(_active(tester, _key('lease-add')), isFalse);
    for (final change in _changes) {
      expect(_active(tester, _onCard(change)), isFalse, reason: change);
    }
    expect(_active(tester, _onCard('lease-commitments')), isTrue, reason: 'reading needs nothing more');
    await _tap(tester, _key('feature-needed-switch-on-supplyExpenses').first);
    expect(workspace.flagWrites.single, {'supplyExpenses': true});
    expect(find.text(_needs), findsNothing);
    for (final change in _changes) {
      expect(_active(tester, _onCard(change)), isTrue, reason: change);
    }
    await _tap(tester, _onCard('lease-notice'));
    expect(_active(tester, _key('notice-save')), isTrue);
    expect(leases.leases, hasLength(1));
  });

  testWidgets('whoever keeps the lease and switches no functions reads who can', (tester) async {
    await _open(tester, expenses: false, may: {WorkspacePermission.manageLease});
    expect(find.textContaining('The owner of the business can switch it on'), findsNWidgets(2));
    expect(_key('feature-needed-switch-on-supplyExpenses'), findsNothing);
  });

  testWidgets('a reader is told nothing, and with the expenses on nobody is', (tester) async {
    await _open(tester, expenses: false, manages: false);
    expect(_onCard('lease-commitments'), findsOneWidget);
    expect(find.textContaining('Needs '), findsNothing);
    await _open(tester, expenses: true);
    expect(find.textContaining('Needs '), findsNothing);
    expect(_active(tester, _key('lease-add')), isTrue);
  });

  testWidgets('switched off while the form is open, the form says so and keeps what was typed', (tester) async {
    final (:workspace, :leases) = await _open(tester, expenses: true);
    await _tap(tester, _onCard('lease-term-add'));
    await _tap(tester, _key('term-kind'));
    await _tap(tester, find.text('Other charge').last);
    await tester.enterText(_key('term-label'), 'Parking');
    await tester.enterText(_key('term-amount'), '80');
    await _tap(tester, _key('term-from'));
    await _tap(tester, find.text('OK'));
    await workspace.setFeatureFlags('ws-1', {'supplyExpenses': false});
    await _tap(tester, _key('term-save'));
    final form = find.ancestor(of: _key('term-save'), matching: find.byType(TaskChoice));
    expect(find.descendant(of: form, matching: find.text(_needs)), findsOneWidget);
    expect(_active(tester, _key('term-save')), isFalse);
    expect(find.byType(SnackBar), findsNothing, reason: 'no error beside the sentence');
    expect(leases.leases.single.terms, hasLength(2));
    await _tap(tester, find.descendant(of: form, matching: _key('feature-needed-switch-on-supplyExpenses')));
    expect(find.text('Parking'), findsOneWidget, reason: 'what was typed stays');
    await _tap(tester, _key('term-save'));
    expect(leases.leases.single.terms.last.label, 'Parking');
    expect(_key('term-save'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px in German, with larger text, the switch is in reach', (tester) async {
      await _open(tester, expenses: false, size: Size(width, 1400), locale: const Locale('de'), textScale: 1.3);
      expect(find.textContaining('die ausgeschaltet ist.'), findsNWidgets(2));
      expect(_key('feature-needed-switch-on-supplyExpenses').first.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _picture(tester, '${width.toInt()}');
    });
  }
}
