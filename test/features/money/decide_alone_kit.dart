// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business for the tests of decisions on one's own: Olga works in it, Marc may join her, and one bill of Olga's over
// 2,664.00 waits. Its page is opened as the approvals queue or the purchases page opens it.
import 'package:deskilo/core/demo/data/purchase_approval_reads.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/navigation/feature_sheets.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setting_edit_sheet.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The setting that lets one person decide their own up to an amount, as the registry defines it.
final ownLimit = SettingDefinition(
  key: 'purchase.single_approval_below_units',
  type: SettingType.integer,
  defaultValue: 0,
  min: 0,
  max: 100000,
  unit: 'currency units',
  group: 'billing',
  scopes: const {SettingScope.workspace},
  editPermission: 'manageBilling',
);

const _rights = {'approveExpenses', 'recordOutgoingPayments', 'issueInvoices', 'managePurchases', 'manageBilling'};

/// From where the page of a document is opened.
enum Entrance { queue, page }

/// Olga's business.
class OwnBusiness implements PurchaseDecisionReads {
  OwnBusiness() {
    purchases
      ..addPendingBill(bill)
      ..billMaker['own'] = 'member-1'
      ..decisionFacts = (_) async => (
        people: [
          (id: 'member-1', name: 'Olga', rights: _rights),
          for (final name in others) (id: 'other-$name', name: name, rights: _rights),
        ],
        limitUnits: await limit(),
        checkerUnits: 0,
        settingsOn: true,
        testSide: testSide,
        practises: testSide,
        now: DateTime.utc(2026, 11, 2, 9),
      );
  }

  /// Whether the business is one that only ever was a test side, which Olga owns.
  bool testSide = false;

  static const bill = PurchaseDetail(
    summary: PurchaseSummary(
      id: 'own',
      kind: PurchaseKind.bill,
      state: PurchaseState.pending,
      category: '',
      reference: 'F-1',
      currency: 'EUR',
      grossCents: 266400,
    ),
    revision: 1,
    lines: [PurchaseLine(lineNo: 1, description: 'Desks', grossCents: 266400)],
    sources: [],
  );

  final purchases = FakePurchaseRepository(workspaceId: 'ws');
  final settings = FakeSettingsRepository([ownLimit]);

  /// The people beside Olga who hold every right.
  List<String> others = [];

  /// Fails the read of what can be decided.
  bool failing = false;

  /// How long the server takes to answer.
  Duration takes = Duration.zero;

  Future<int> limit() async {
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    return ((await settings.load('ws')).effective[ownLimit.key]! as num).toInt();
  }

  @override
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId) async =>
      failing ? throw StateError('no answer') : purchases.decision(workspaceId, purchaseId);

  PurchaseState get state => purchases.documents.first.summary.state;

  /// Opens the bill from [entrance].
  Future<void> open(WidgetTester tester, Entrance entrance, {Locale locale = const Locale('en')}) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value('u1')),
          purchaseApprovalAccessProvider.overrideWith((ref, id) => true),
          purchaseRepositoryProvider.overrideWithValue(purchases),
          purchaseDecisionReadsProvider.overrideWithValue(this),
          purchaseApprovalReadsProvider.overrideWithValue(
            FakePurchaseApprovalReads(purchases, allowedWorkspaceId: 'ws', thresholdUnits: (_) => limit()),
          ),
          settingsRepositoryProvider.overrideWithValue(settings),
          settingEditOpenerProvider.overrideWithValue(SettingEditSheet.openKey),
          settingsBundleLoaderProvider.overrideWithValue(() async => [ownLimit]),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: switch (entrance) {
            Entrance.page => const PurchaseRecord(workspaceId: 'ws', purchaseId: 'own', held: _rights),
            Entrance.queue => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                  child: const Text('Open'),
                ),
              ),
            ),
          },
        ),
      ),
    );
    if (entrance == Entrance.queue) await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }
}

final approveButton = find.byKey(const ValueKey('purchase-approve'));
final rejectButton = find.byKey(const ValueKey('purchase-reject'));
final waitingFor = find.byKey(const ValueKey('purchase-waiting-for'));
