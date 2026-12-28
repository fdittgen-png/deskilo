// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet "What your invoices must state", opened from the banner of a refused invoice: it asks only what is
// missing, refuses an empty required field under it, saves with everything else unchanged, keeps what was typed when
// the save fails, and is not offered to a person who may not change the business.
import 'package:deskilo/features/money/domain/invoice_issue_readiness.dart';
import 'package:deskilo/features/money/presentation/screens/money_view_data.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_missing_banner.dart';
import 'package:deskilo/features/money/presentation/widgets/master_data_pickers.dart';
import 'package:deskilo/features/money/presentation/widgets/seller_facts_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

final _en = AppLocalizationsEn();

/// A workspace whose legal identity cannot be saved while [down].
class _Workspaces extends FakeWorkspaceRepository {
  _Workspaces() : super.withWorkspace();

  bool down = true;

  @override
  Future<void> setLegalIdentity(
    String workspaceId, {
    required String vatRegime,
    required String vatId,
    required String legalId,
    required String taxExemptionReason,
    required String street,
    required String city,
    required String postalCode,
    required String vatAccount,
    required Map<String, Object?> invoiceLegal,
  }) => down
      ? Future.error(StateError('the server is away'))
      : super.setLegalIdentity(
          workspaceId,
          vatRegime: vatRegime,
          vatId: vatId,
          legalId: legalId,
          taxExemptionReason: taxExemptionReason,
          street: street,
          city: city,
          postalCode: postalCode,
          vatAccount: vatAccount,
          invoiceLegal: invoiceLegal,
        );
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late int filled;
  late DemoMoney money;

  setUp(() {
    filled = 0;
    money = DemoMoney();
  });

  /// The banner of an invoice that lacks [missing], of a French business stored as [change] leaves it.
  Future<FakeWorkspaceRepository> pump(
    WidgetTester tester,
    List<String> missing, {
    FakeWorkspaceRepository? repo,
    Map<String, Object?> legal = const {'payment_terms': '14 days'},
    String country = 'FR',
    DateTime? answeredAt,
    Set<WorkspacePermission>? permissions,
    Size size = const Size(390, 1400),
  }) async {
    final workspaces = repo ?? FakeWorkspaceRepository.withWorkspace();
    workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(
      countryCode: country,
      vatRegimeConfirmedAt: answeredAt,
      vatAccount: '445710',
      invoiceLegal: Map<String, dynamic>.from(legal),
    );
    await pumpApp(
      tester,
      Scaffold(
        body: InvoiceMissingBanner(
          l10n: _en,
          block: InvoiceIssueBlock.missing,
          missing: missing,
          onFilled: () => filled++,
        ),
        // the field a purchase order's line picks its VAT rate in
        bottomNavigationBar: VatRatePicker(rateId: null, percent: null, undecided: true, label: _en.purchaseOrderVatRate, onChanged: (_) {}),
      ),
      size: size,
      overrides: [
        ...standardTestOverrides(workspace: workspaces, money: money),
        testReadyWorkspaceContext(),
        if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
      ],
    );
    await tester.pumpAndSettle();
    return workspaces;
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text(_en.sellerFactsEnter));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(_key('seller-facts-save'));
    await tester.tap(_key('seller-facts-save'));
    await tester.pumpAndSettle();
  }

  testWidgets('a missing address asks the address alone; every other fact stays as it was', (tester) async {
    final workspaces = await pump(tester, const ['seller_address', 'buyer_name'], answeredAt: DateTime.utc(2026));
    await open(tester);
    expect(find.text(_en.sellerFactsTitle), findsOneWidget);
    expect(_key('legal-identity-street'), findsOneWidget);
    expect(_key('seller-facts-regime'), findsNothing);
    expect(_key('seller-facts-legal-id'), findsNothing);
    expect(_key('seller-facts-vat-id'), findsNothing);
    await tester.enterText(_key('legal-identity-street'), '4 rue des Lilas');
    await tester.enterText(_key('legal-identity-postal-code'), '34120');
    await tester.enterText(_key('legal-identity-city'), 'Pézenas');
    await save(tester);
    expect(find.text(_en.sellerFactsTitle), findsNothing);
    expect(filled, 1, reason: 'the invoice is judged again');
    final saved = workspaces.workspaces.first;
    expect((saved.street, saved.postalCode, saved.city), ('4 rue des Lilas', '34120', 'Pézenas'));
    expect(saved.vatRegime, 'not_subject');
    expect(saved.vatAccount, '445710');
    expect(saved.invoiceLegal, {'payment_terms': '14 days'});
  });

  testWidgets('an empty required field is refused under it and nothing is saved', (tester) async {
    final workspaces = await pump(tester, const ['seller_address', 'seller_regime_unconfirmed']);
    await open(tester);
    await tester.enterText(_key('legal-identity-street'), '');
    await save(tester);
    expect(find.text(_en.sellerFactsRequired), findsWidgets);
    expect(find.text(_en.sellerFactsAnswerRequired), findsOneWidget, reason: 'no answer is preselected');
    expect(workspaces.workspaces.first.vatRegimeConfirmedAt, isNull);
    expect(filled, 0);
  });

  testWidgets('"We charge VAT" asks the VAT number, and brings the usual rates', (tester) async {
    final workspaces = await pump(tester, const ['seller_regime_unconfirmed']);
    await open(tester);
    expect(_key('seller-facts-vat-id'), findsNothing);
    await tester.tap(_key('seller-facts-regime-vat_registered'));
    await tester.pumpAndSettle();
    expect(find.text(_en.sellerFactsAnswerRequired), findsNothing);
    await tester.enterText(_key('seller-facts-vat-id'), 'FR12');
    await save(tester);
    expect(find.text(_en.sellerFactsVatIdFormat), findsOneWidget);
    await tester.enterText(_key('seller-facts-vat-id'), 'FR12812345678');
    await save(tester);
    final saved = workspaces.workspaces.first;
    expect((saved.vatRegime, saved.vatId), ('vat_registered', 'FR12812345678'));
    expect(money.vatRates.where((rate) => rate.isDefault).single.percent, 20);
    // a purchase order's line offers them at once
    await tester.tap(find.byType(VatRatePicker));
    await tester.pumpAndSettle();
    for (final percent in ['20', '10', '5.5', '2.1']) {
      expect(find.textContaining('$percent%'), findsWidgets, reason: percent);
    }
  });

  testWidgets('an Italian association says it is under art. 86, and its other terms stay', (tester) async {
    final workspaces = await pump(tester, const ['seller_regime_unconfirmed'], country: 'IT');
    await open(tester);
    await tester.tap(_key('seller-facts-regime-not_subject'));
    await tester.pumpAndSettle();
    await tester.tap(_key('seller-facts-flat-rate-associations'));
    await tester.pumpAndSettle();
    expect(find.textContaining('art. 86, D.Lgs. 117/2017'), findsOneWidget);
    await save(tester);
    expect(workspaces.workspaces.first.invoiceLegal, {'payment_terms': '14 days', 'flat_rate_regime': 'associations'});
  });

  testWidgets('a small French business reads art. 293 B and gives its SIREN', (tester) async {
    final workspaces = await pump(tester, const ['seller_regime_unconfirmed']);
    await open(tester);
    await tester.tap(_key('seller-facts-regime-exempt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('art. 293 B du CGI'), findsOneWidget);
    expect(find.textContaining('SIREN'), findsOneWidget);
    await save(tester);
    expect(find.text(_en.sellerFactsRequired), findsOneWidget);
    await tester.enterText(_key('seller-facts-legal-id'), '812345678');
    await save(tester);
    final saved = workspaces.workspaces.first;
    expect((saved.vatRegime, saved.legalId), ('exempt', '812345678'));
  });

  testWidgets('a save that fails says so and keeps what was typed', (tester) async {
    final repo = _Workspaces();
    await pump(tester, const ['seller_address'], repo: repo, answeredAt: DateTime.utc(2026));
    await open(tester);
    await tester.enterText(_key('legal-identity-street'), '4 rue des Lilas');
    await tester.enterText(_key('legal-identity-postal-code'), '34120');
    await tester.enterText(_key('legal-identity-city'), 'Pézenas');
    await save(tester);
    expect(_key('form-sheet-error'), findsOneWidget);
    expect(find.text('4 rue des Lilas'), findsOneWidget);
    expect(filled, 0);
    repo.down = false;
    await save(tester);
    expect(repo.workspaces.first.city, 'Pézenas');
    expect(filled, 1);
  });

  testWidgets('without the right to change the business there is no button, but who can enter it', (tester) async {
    await pump(tester, const ['seller_address'], permissions: const {WorkspacePermission.issueInvoices});
    expect(find.text(_en.sellerFactsEnter), findsNothing);
    expect(_key('inline-banner-action'), findsNothing);
    expect(find.textContaining(_en.sellerFactsOwner), findsOneWidget);
  });

  testWidgets('what the sheet cannot ask still leads to the legal identity', (tester) async {
    await pump(tester, const ['seller_region']);
    expect(find.text(_en.invoiceEInvoiceGapsOpenIdentity), findsOneWidget);
    expect(find.text(_en.sellerFactsEnter), findsNothing);
  });

  testWidgets('a fact of the customer offers neither', (tester) async {
    await pump(tester, const ['buyer_name']);
    expect(_key('inline-banner-action'), findsNothing);
  });

  testWidgets('closing the sheet unsaved answers that nothing was entered', (tester) async {
    bool? saved;
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            // a document's form holds its workspace long before anything is refused
            ref.watch(currentWorkspaceProvider);
            return TextButton(
              onPressed: () async =>
                  saved = await showSellerFactsSheet(context, MoneyViewData.storedSeller(ref), const ['seller_address']),
              child: const Text('open'),
            );
          },
        ),
      ),
      overrides: [...standardTestOverrides(money: money), testReadyWorkspaceContext()],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(_en.sellerFactsIntro), findsOneWidget);
    Navigator.of(tester.element(_key('seller-facts-save'))).pop();
    await tester.pumpAndSettle();
    expect(saved, isFalse);
  });

  testWidgets('at a desk window the sheet asks the same', (tester) async {
    await pump(tester, const ['seller_address', 'seller_regime_unconfirmed'], size: const Size(1440, 900));
    await open(tester);
    expect(_key('legal-identity-city'), findsOneWidget);
    expect(_key('seller-facts-regime'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
