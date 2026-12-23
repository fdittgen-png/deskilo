// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The equipment while the app is being filmed: the register and the lines to register name an invented seller, the one of
// the supplier's own page, and what is registered or decided from them is the true record.
import 'dart:async';

import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/demo/data/workspace_asset_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/workspace_asset.dart';
import 'package:deskilo/features/money/presentation/widgets/equipment_sheet.dart';
import 'package:deskilo/features/money/providers/asset_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

/// The true name of the seller.
const _seller = 'Vendeur Vrai';

/// A register whose reads wait for [gate] while there is one; completed with an error, they fail with it.
class _Register extends FakeWorkspaceAssetRepository {
  _Register()
    : super(
        assets: const [
          WorkspaceAsset(
            id: 'a',
            revision: 1,
            assetNumber: 1,
            description: 'Printer',
            currency: 'EUR',
            acquisitionCostCents: 90000,
            supplierName: _seller,
            originalReference: 'P-1',
            decision: AssetDecision.pending,
            state: AssetState.candidate,
          ),
        ],
        lines: const [
          AssetCandidateLine(
            purchaseId: 'p',
            lineNo: 2,
            description: 'Ladder',
            grossCents: 12000,
            currency: 'EUR',
            supplierName: _seller,
          ),
        ],
      );

  /// Holds the next reads back until it completes.
  Completer<void>? gate;

  @override
  Future<List<WorkspaceAsset>> fetchAssets(String workspaceId) async {
    await gate?.future;
    return super.fetchAssets(workspaceId);
  }
}

/// The register a test looks into, and its switch for the filming.
typedef _Opened = ({_Register register, RecordingOverride filming});

/// Opens the equipment of a business whose seller is a member as well.
Future<_Opened> _open(WidgetTester tester, {required bool filmed}) async {
  final suppliers = FakeSupplierRepository();
  final supplier = await suppliers.save('ws', const SupplierDraft(name: _seller));
  suppliers.partyMembers[supplier] = 'member-7';
  final register = _Register();
  final filming = recordingSwitch(start: filmed);
  await pumpApp(
    tester,
    const Scaffold(
      body: SingleChildScrollView(child: EquipmentView(workspaceId: 'ws', canRegister: true, canDecide: true)),
    ),
    size: const Size(1200, 2000),
    overrides: [
      filming.override,
      workspaceAssetRepositoryProvider.overrideWithValue(register),
      supplierRepositoryProvider.overrideWithValue(suppliers),
    ],
  );
  await _settle(tester);
  return (register: register, filming: filming);
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Taps what has [key] and lets the page answer.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// Switches filming [on] or off below the page and lets it answer.
Future<void> _turn(WidgetTester tester, _Opened o, {required bool on}) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);
  container.read(o.filming.filming.notifier).turn(on: on);
  await _settle(tester);
}

void main() {
  /// The name the seller's own page shows.
  final shown = recordingName('member-7', _seller);

  testWidgets('the equipment names the invented seller, and what is registered and decided is the true record', (
    tester,
  ) async {
    final o = await _open(tester, filmed: true);
    expect(find.textContaining(_seller), findsNothing);
    expect(find.textContaining(shown), findsOneWidget);

    await _tap(tester, 'equipment-register');
    await _tap(tester, 'equipment-line');
    expect(find.textContaining(_seller), findsNothing);
    await tester.tap(find.textContaining('Ladder').last);
    await _settle(tester);
    await _tap(tester, 'equipment-register-save');
    expect(o.register.assets.last.description, 'Ladder');
    expect(o.register.assets.last.supplierName, _seller);

    await _tap(tester, 'equipment-decide-a');
    await tester.enterText(find.byKey(const ValueKey('equipment-basis')), 'Lasting');
    await _tap(tester, 'equipment-decide-save');
    final decided = o.register.assets.firstWhere((a) => a.id == 'a');
    expect(decided.decisionBasis, 'Lasting');
    expect(decided.supplierName, _seller);
  });

  testWidgets('a registration open when filming starts hides the seller and keeps what was entered', (tester) async {
    final o = await _open(tester, filmed: false);
    await _tap(tester, 'equipment-register');
    await _tap(tester, 'equipment-line');
    await tester.tap(find.textContaining('Ladder').last);
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('equipment-name')), 'Long ladder');

    await _turn(tester, o, on: true);
    expect(find.textContaining(_seller), findsNothing);
    expect(find.text('Long ladder'), findsOneWidget);
    await _tap(tester, 'equipment-register-save');
    final registered = o.register.assets.last;
    expect((registered.description, registered.supplierName), ('Long ladder', _seller));
  });

  testWidgets('the equipment drops the seller of before when filming starts or ends', (tester) async {
    final o = await _open(tester, filmed: false);
    expect(find.textContaining(_seller), findsOneWidget);

    final gate = o.register.gate = Completer<void>();
    await _turn(tester, o, on: true);
    expect(find.textContaining(_seller), findsNothing, reason: 'while it reads');
    gate.completeError(StateError('no answer'));
    await _settle(tester);
    expect(find.textContaining(_seller), findsNothing, reason: 'after the failure');
    expect(find.byType(ReadFailureBanner), findsOneWidget);

    o.register.gate = null;
    await tester.tap(find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)));
    await _settle(tester);
    expect(find.textContaining(shown), findsOneWidget);

    final last = o.register.gate = Completer<void>();
    await _turn(tester, o, on: false);
    expect(find.textContaining(shown), findsNothing, reason: 'filming ended, while it reads');
    expect(find.byKey(const ValueKey('equipment-decide-a')), findsNothing, reason: 'no form opens from an invented record');
    last.complete();
    await _settle(tester);
    expect(find.textContaining(_seller), findsOneWidget);
  });
}
