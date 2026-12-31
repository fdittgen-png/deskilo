// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo refuses what the server refuses while a function of tax, money, services or customers is switched off: with
// the same code, the same detail, and after the right was asked. What was there before, and what ends something, goes on.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_house_reveal.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/application/save_designs.dart';
import 'package:deskilo/features/money/application/save_invoice_look.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/domain/tax_exemption_certificate.dart';
import 'package:deskilo/features/money/providers/sales_tax_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_document_model/address_window_kind.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A member of the first business of the Demo without any right in its money.
const _noRight = Member(
  id: 'member-2', workspaceId: 'ws-1', userId: 'user-2', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// Another rate than the ones of the Demo.
const _rate = VatRate(id: 'v-new', label: 'Other', percent: 11, isDefault: true);

const _draft = BillingPartyDraft(company: 'Kontor Nord', countryCode: 'DE');
const _address = CustomerAddressDraft(label: 'Works', street: 'Hafenweg 3', postalCode: '20457', city: 'Hamburg', countryCode: 'DE');

typedef _Act = Future<Object?> Function(DemoFixture demo);

/// An act of the business that answers nothing.
_Act _done(Future<void> Function(DemoFixture demo) act) => (demo) => act(demo).then((_) => null);

/// A consumption written for [memberId].
Future<Object?> _charge(DemoFixture demo, String memberId) => demo.money.accountCommands.recordServiceCharge(
      ServiceChargeRequest(
        workspaceId: 'ws-1',
        subjectMemberId: memberId,
        serviceId: demo.money.services.first.id,
        quantity: 1,
        period: '2026-08',
        requestId: 'charge-$memberId',
        expectedUnitCents: demo.money.services.first.priceCents,
      ),
    );

/// The certificate of a member who pays no sales tax, written through the store the Demo hands to the app.
Future<void> _certify(DemoFixture demo) async {
  final container = ProviderContainer(overrides: demoOverrides(demo));
  addTearDown(container.dispose);
  await container.read(salesTaxRepositoryProvider).saveCertificate(TaxExemptionCertificateDraft(
        workspaceId: 'ws-1',
        memberId: 'member-2',
        kind: 'resale',
        state: 'NY',
        number: '1',
        validFrom: demo.seededAt,
      ));
}

/// What the server refuses while the function is off, by function.
final Map<WorkspaceFeature, Map<String, _Act>> _refused = {
  WorkspaceFeature.vatManagement: {
    'set_vat_rates over rates': _done((d) => d.money.taxReporting.setVatRates('ws-1', const [_rate])),
  },
  WorkspaceFeature.vatCounterparty: {
    'set_member_vat_treatment': _done((d) => d.workspaces.setMemberVatTreatment('member-2', 'exempt', 'why')),
  },
  WorkspaceFeature.vatDeclarations: {
    'save_vat_declaration': (d) => d.money.taxReporting.saveVatDeclaration(
        workspaceId: 'ws-1', periodStart: DateTime.utc(2026), periodEnd: DateTime.utc(2026, 1, 31)),
  },
  WorkspaceFeature.salesTax: {'set_tax_exemption_certificate': _done(_certify)},
  WorkspaceFeature.numberSequences: {
    'set_number_sequence': _done((d) => d.money.numbering.setNumberSequence('ws-1', d.money.numberSequences.values.first)),
  },
  WorkspaceFeature.onlinePayments: {
    'set_payment_credentials': _done(
        (d) => d.money.paymentGateway.setPaymentCredentials('ws-1', PaymentProvider.stripe, const {'secret_key': 'k'})),
  },
  WorkspaceFeature.dunning: {
    'set_dunning_rules': _done((d) => d.money.dunning.setDunningRules('ws-1', const DunningRules(automatic: true))),
  },
  WorkspaceFeature.invoicePdfTemplate: {
    'set_invoice_pdf_template with new words': _done((d) => d.money.reportTemplates.setInvoicePdfTemplate(
        'ws-1', d.money.pdfTemplate.copyWith(invoice: const ReportBands(header: 'Words nobody stored')))),
    'set_invoice_pdf_template_v2 with new words': _done((d) => SaveInvoiceLook(SaveDesigns(d.money.reportTemplates))
        .apply('ws-1', const ReportBands(header: 'Words nobody stored'), opened: d.money.pdfTemplate)),
  },
  WorkspaceFeature.einvoiceCustomerDelivery: {
    'set_einvoice_credentials with the customers\' service': _done(
        (d) => d.money.eInvoices.setEInvoiceCredentials('ws-1', const {'customer_client_id': 'another'})),
  },
  WorkspaceFeature.memberPaymentTerms: {
    'request_payment_terms_change': (d) =>
        d.events.requestPaymentTermsChange('member-2', terms: const PaymentTerms(paymentTerms: '30 days')),
  },
  WorkspaceFeature.services: {
    'create_service_v1': (d) => d.money.commercialTerms.createService('ws-1', name: 'Locker', priceCents: 500),
    'record_service_charge_v1 for somebody else': (d) => _charge(d, 'member-2'),
  },
  WorkspaceFeature.billingCustomers: {
    'billing_customer_create_once': (d) => d.stores.home.billingCustomers.create('ws-1', _draft, requestId: 'new'),
    'save_customer_group_v1 of a new group': (d) =>
        d.stores.home.billingCustomers.groups.save('ws-1', code: 'NEW', name: 'New', requestId: 'group'),
    'set_customer_group_v1 with a group': _done((d) => d.stores.home.billingCustomers.groups.give('ws-1', _customer(d), 'g')),
    'save_customer_address_v1 of a new address': (d) =>
        d.stores.home.billingCustomers.addresses.save('ws-1', _customer(d), _address, requestId: 'address'),
  },
};

/// A customer the first business has.
String _customer(DemoFixture demo) =>
    demo.stores.home.billingCustomers.of('ws-1').firstWhere((c) => c.isCustomerOnly).subjectId;

/// The Demo with [off] switched off in its first business and everything else on.
DemoFixture _demo([Set<WorkspaceFeature> off = const {}]) {
  // opened as the app opens it: the business tells its money there what is switched on
  final demo = DemoFixture.build()..space(DemoSpaceKey.home);
  final first = demo.workspaces.workspaces.first;
  demo.workspaces.workspaces[0] = first.copyWith(
      featureFlags: {...first.featureFlags, for (final f in WorkspaceFeature.values) f.dbKey: !off.contains(f)});
  return demo;
}

/// [feature] switched off, with the orders to suppliers too where these make services of their own.
DemoFixture _without(WorkspaceFeature feature) =>
    _demo({feature, if (feature == WorkspaceFeature.services) WorkspaceFeature.purchaseOrders});

/// Refused with [code] and [details].
Matcher _refuses(String code, [Object? details = anything]) => throwsA(isA<PostgrestException>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.details, 'details', details));

/// A new customer refused for want of the right, in the shape the customers' page reads.
final _refusesCustomer = throwsA(
    isA<BillingCustomerRefusal>().having((e) => e.kind, 'kind', BillingCustomerRefusalKind.notAllowed));

void main() {
  for (final MapEntry(key: feature, value: acts) in _refused.entries) {
    for (final MapEntry(key: name, value: act) in acts.entries) {
      test('${feature.name}: $name is refused while it is off, and not while it is on', () async {
        final on = _demo();
        if (name.startsWith('set_customer_group')) {
          // the group a customer is given has to be there
          final group = await on.stores.home.billingCustomers.groups.save('ws-1', code: 'G', name: 'G', requestId: 'g');
          await on.stores.home.billingCustomers.groups.give('ws-1', _customer(on), group.id);
        } else {
          await expectLater(act(on), completes);
        }
        await expectLater(act(_without(feature)), _refuses(DkCode.dkg01, '{"feature":"${feature.dbKey}"}'));
      });

      test('${feature.name}: $name tells who has no right that first', () async {
        final demo = _without(feature);
        final customers = demo.stores.home.billingCustomers;
        if (feature == WorkspaceFeature.billingCustomers) customers.mayManage = () => false;
        demo.workspaces.myMember = _noRight;
        final own = name.contains('somebody else') ? _charge(demo, 'member-1') : act(demo);
        await expectLater(own, name.startsWith('billing_customer') ? _refusesCustomer : _refuses(DkCode.dkn01));
      });
    }
  }

  test('one\'s own consumption takes no right: there the function is what is missing', () async {
    final demo = _without(WorkspaceFeature.services)..workspaces.myMember = _noRight;
    await expectLater(_charge(demo, _noRight.id), _refuses(DkCode.dkg01, '{"feature":"services"}'));
  });

  test('what was there before, what ends something and what a file brings go on', () async {
    final demo = _demo();
    final customers = demo.stores.home.billingCustomers;
    final customer = _customer(demo);
    final group = await customers.groups.save('ws-1', code: 'G', name: 'G', requestId: 'g');
    await customers.groups.give('ws-1', customer, group.id);
    final address = await customers.addresses.save('ws-1', customer, _address, requestId: 'a');
    demo.money.einvoiceConfig['customer_client_id'] = 'stored';
    final first = demo.workspaces.workspaces.first;
    demo.workspaces.workspaces[0] =
        first.copyWith(featureFlags: {for (final f in _refused.keys) f.dbKey: false, 'purchaseOrders': false});

    await demo.workspaces.setMemberVatTreatment('member-2', 'auto', '');
    await demo.money.taxReporting.setVatRates('ws-1', const []);
    await demo.money.taxReporting.setVatRates('ws-1', const [_rate]);
    await demo.events.requestPaymentTermsChange('member-2', terms: const PaymentTerms());
    await demo.money.paymentGateway.setPaymentCredentials('ws-1', PaymentProvider.stripe, const {'secret_key': ' '});
    await demo.money.eInvoices.setEInvoiceCredentials('ws-1', const {'customer_client_id': 'stored'});
    // the place of the address and words that are stored already
    await demo.money.reportTemplates.setInvoicePdfTemplate(
        'ws-1', demo.money.pdfTemplate.copyWith(addressWindow: () => AddressWindow.values.last));
    await customers.groups.save('ws-1', existing: group, code: 'G', name: 'Regulars', requestId: 'g2');
    await customers.groups.give('ws-1', customer, null);
    await customers.addresses.save('ws-1', customer, _address, existing: address, requestId: 'a2');
    await customers.createFromFile('ws-1', _draft, requestId: 'file');
  });

  test('an order to a supplier makes its item while the services are off', () async {
    final demo = _demo({WorkspaceFeature.services});
    await expectLater(demo.money.commercialTerms.createService('ws-1', name: 'Paper', priceCents: 0), completes);
  });

  test('a new house takes the services of its head, switched off, whether it uses services or not', () async {
    final revealed = DemoFixture.build();
    await revealDemoHouse(revealed, name: 'Annex');
    expect(revealed.house.money.services.map((s) => s.name), isNotEmpty);

    final demo = _without(WorkspaceFeature.services);
    demo.money.commercialTerms.takeFromHead('ws-1', 'Locker');
    expect(demo.money.services.last.name, 'Locker');
    expect(demo.money.services.last.active, isFalse);
  });
}
