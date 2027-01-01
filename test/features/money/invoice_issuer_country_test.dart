// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5291 -- an invoice issued from a site in another country (#5113, 1212) shows, prints and exports THAT site's
// country, and a later change of the business's country changes none of the three.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_issuer_country.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// An invoice of a French business issued from its site in Switzerland, to a Swiss client: the seller party and the
/// legal snapshot froze CH. [sellerCountry] '' models a seller party that froze no country of its own.
Invoice _fromSwissSite({String sellerCountry = 'CH'}) => Invoice.fromRow({
      'id': 'inv-ch',
      'workspace_id': 'ws-1',
      'member_id': 'member-1',
      'number': 'F-2026-0042',
      'issued_at': '2026-11-02T09:00:00Z',
      'period': '2026-10',
      'title': '2026-10',
      'lines': [
        {'kind': 'subscription', 'label': 'Desk', 'amount_cents': 12000, 'vat_percent': 8.1, 'vat_category': 'S'},
      ],
      'total_cents': 12000,
      'currency': 'EUR',
      'member_name': 'Client',
      'member_address': '',
      'workspace_name': 'Test Space',
      'workspace_address': '',
      'issuer_name': 'F',
      'signature': 'f' * 64,
      'parties': {
        'seller': {
          'name': 'Test Space',
          'street': 'Rue du Rhône 1',
          'postal_code': '1204',
          'city': 'Genève',
          'country': sellerCountry,
          'site': 'Genève',
          'site_default': false,
          'vat_regime': 'vat_registered',
        },
        'buyer': {
          'name': 'Client',
          'street': 'Bahnhofstrasse 2',
          'postal_code': '8001',
          'city': 'Zürich',
          'country': 'CH',
        },
      },
      'vat_totals': [
        {'percent': 8.1, 'category': 'S', 'gross_cents': 12000, 'net_cents': 11101, 'vat_cents': 899},
      ],
      'legal_snapshot': {'seller_country': 'CH'},
    }, clock: (at) => at);

Workspace _business(String country) => FakeWorkspaceRepository.withWorkspace().workspaces.single.copyWith(
      countryCode: country,
    );

void main() {
  setUpAll(initializeDateFormatting);

  test('the stored issuer country wins over the business, which only stands in for a document that stored none', () {
    expect(invoiceIssuerCountry(_fromSwissSite(), businessCountry: 'FR'), 'CH');
    expect(invoiceIssuerCountry(_fromSwissSite(sellerCountry: ''), businessCountry: 'DE'), 'CH');
    final draft = _fromSwissSite().copyWith(legalSnapshot: null, sellerParty: null);
    expect(invoiceIssuerCountry(draft, businessCountry: 'de'), 'DE');
  });

  /// The detail sheet of [invoice], opened in a business in France held by [workspaces].
  Future<ProviderContainer> openSheet(WidgetTester tester, Invoice invoice, FakeWorkspaceRepository workspaces) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspaces, money: DemoMoney()),
        testSwitchableReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(invoice: invoice, match: null, canIssue: true, isEu: true),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('open'))));
  }

  FakeWorkspaceRepository frenchBusiness() {
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(countryCode: 'FR');
    return workspaces;
  }

  final einvoice = find.byKey(const ValueKey('invoice-einvoice-action'));

  testWidgets('screen (control): an invoice issued at home in France offers the EU e-invoice', (tester) async {
    await openSheet(
      tester,
      _fromSwissSite(sellerCountry: 'FR').copyWith(legalSnapshot: {'seller_country': 'FR'}),
      frenchBusiness(),
    );
    expect(einvoice, findsOneWidget);
  });

  testWidgets('screen: the detail sheet judges the invoice by the Swiss site it was issued from, before and after '
      'the business changes its country', (tester) async {
    final workspaces = frenchBusiness();
    final container = await openSheet(tester, _fromSwissSite(), workspaces);
    // Issued from Switzerland: no EU e-invoice, although the business is French.
    expect(einvoice, findsNothing);
    // The business moves to Germany afterwards: the open sheet answers again, and still from Switzerland.
    await workspaces.updateWorkspaceLocale('ws-1', countryCode: 'DE', currencyCode: 'EUR', timezone: 'Europe/Berlin');
    container.invalidate(myWorkspacesProvider);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(currentWorkspaceProvider).value?.countryCode, 'DE');
    expect(einvoice, findsNothing);
  });

  test('print: the document reads the Swiss site, so the Swiss client is domestic and the mentions are Swiss, '
      'whatever the business country is today', () {
    Map<String, Object?> printed(String business) => invoiceReportData(
          const ReportStrings(),
          _fromSwissSite(),
          workspace: _business(business),
          proforma: false,
          copy: false,
          reference: ActiveTaxReference.current,
        );
    final swiss = printed('CH');
    final address = '${swiss['client_address']}';
    expect(address, contains('Zürich'));
    expect(address.split('\n'), isNot(contains('CH')), reason: 'a client in the issuer country is domestic');
    for (final business in ['FR', 'DE']) {
      final data = printed(business);
      for (final key in ['client_address', 'seller_vat_id', 'special_mentions', 'exemption_reason',
        'vat_exigibility_mention']) {
        expect(data[key], swiss[key], reason: '$key, business in $business');
      }
    }
  });

  test('export: the UBL names the Swiss site as the seller country, also when the party froze none, before and '
      'after the business changes its country', () {
    String sellerCountryOf(Invoice invoice, String business) {
      final workspace = _business(business);
      final xml = buildChannelEInvoiceXml(
        EInvoiceFormat.en16931Ubl,
        EInvoiceInput(
          paymentReferenceRules: installedPaymentReferenceRules,
          nationalRules: installedNationalInvoiceRules,
          invoice: invoice,
          seller: sellerOf(invoice, workspace),
          buyer: buyerOf(invoice, workspace),
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
        ),
      );
      final supplier = RegExp(r'<cac:AccountingSupplierParty>([\s\S]*?)</cac:AccountingSupplierParty>')
          .firstMatch(xml)!
          .group(1)!;
      return RegExp(r'<cbc:IdentificationCode>(\w+)</cbc:IdentificationCode>').firstMatch(supplier)!.group(1)!;
    }

    for (final business in ['FR', 'DE']) {
      expect(sellerCountryOf(_fromSwissSite(), business), 'CH', reason: 'business in $business');
      expect(sellerCountryOf(_fromSwissSite(sellerCountry: ''), business), 'CH',
          reason: 'party without a country, business in $business');
    }
  });
}
