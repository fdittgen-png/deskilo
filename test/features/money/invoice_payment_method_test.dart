// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice of an order says how it will be paid: the sentence the order prints, after the payment terms, in the
// document's language; an invoice that names no method, or a word this app does not know, prints what it always printed.
// The Demo's invoice of an order takes the order's method as the server's does.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/payment_method_labels.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The stored row of an invoice; [method] is what the server wrote, null on one issued before.
Map<String, dynamic> _row(String? method) => {
  'id': 'i1',
  'workspace_id': 'w1',
  'member_id': 'm1',
  'number': 'F-2026-0007',
  'issued_at': '2026-12-01T10:00:00Z',
  'title': '2026-12-01',
  'lines': <Object?>[],
  'total_cents': 12000,
  'currency': 'EUR',
  'signature': 'f',
  'payment_method': ?method,
};

/// What the invoice with [method] prints, in the language of [l10n].
Map<String, Object?> _printed(AppLocalizations l10n, String? method) => invoiceReportData(
  reportStringsOf(l10n, formatLocale: null),
  Invoice.fromRow(_row(method), clock: (at) => at),
  reference: const TaxReferenceSet([]),
  proforma: false,
  copy: false,
);

void main() {
  test('the invoice prints the order\'s sentence after its payment terms, in five languages', () {
    expect(AppLocalizations.supportedLocales, hasLength(5));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final terms = _printed(l10n, null)['payment_terms']! as String;
      expect(terms, isNotEmpty);
      for (final method in PaymentMethod.values) {
        expect(
          _printed(l10n, method.wireName)['payment_terms'],
          '$terms ${l10n.orderPaymentMethodLine(paymentMethodLabel(l10n, method))}',
          reason: '$locale ${method.name}',
        );
      }
    }
  });

  test('without a method, or with a word this app does not know, everything prints as before', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(Invoice.fromRow(_row(null), clock: (at) => at).paymentMethod, '');
    expect(Invoice.fromRow(_row('barter'), clock: (at) => at).paymentMethod, 'barter', reason: 'the raw word is kept');
    expect(_printed(l10n, 'barter'), _printed(l10n, null));
  });

  test('every method but "other" has its own payment means in the electronic invoice', () {
    expect(
      [for (final m in PaymentMethod.values) if (PaymentMeans.ofMethod(m.wireName) == null) m],
      [PaymentMethod.other],
    );
  });

  test('an online wallet is named in the electronic invoice as the app names it, in five languages', () {
    for (final method in PaymentMethod.values) {
      final service = PaymentMeans.ofMethod(method.wireName) == PaymentMeans.onlineService;
      for (final locale in AppLocalizations.supportedLocales) {
        expect(
          PaymentMeans.serviceNameOf(method.wireName),
          service ? paymentMethodLabel(lookupAppLocalizations(locale), method) : '',
          reason: '$locale ${method.name}',
        );
      }
    }
  });

  test('the Demo\'s invoice of an order takes the method of the order, also after an amendment', () async {
    const ws = demoFirstSpaceId;
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(ws);
    container.read(standaloneInvoiceCommandsProvider);
    final orders = container.read(customerOrderRepositoryProvider);
    final day = fixture.seededAt;
    // a customer at home: an order for one abroad needs more than a method
    const subject = 'demo-customer-lumi';

    OrderDraftInput input(PaymentMethod? method) => OrderDraftInput(
      subjectId: subject,
      orderedOn: day,
      header: CustomerOrderHeader({CustomerOrderHeader.paymentMethodKey: method?.wireName}),
      lines: const [
        StandaloneLine(description: 'Delivery', quantity: '1', unitCode: 'job', unitLabel: 'job', unitPrice: '6'),
      ],
    );
    Future<String> confirmed(OrderSaved saved) async {
      await orders.confirm(ws, saved.orderId, revision: saved.revision, version: saved.version);
      return saved.orderId;
    }

    /// The method on the invoice of the order [id].
    Future<String> invoiced(String id) async {
      final due = day.add(const Duration(days: 14));
      final prep = await orders.prepareInvoice(ws, id, serviceDate: day, dueOn: due);
      final made = await orders.invoice(ws, id, draftRevision: prep.draftRevision, requestId: 'request-$id');
      final invoices = fixture.space(DemoSpaceKey.home).money.invoices;
      return invoices.singleWhere((i) => i.id == made.invoiceId).paymentMethod;
    }

    final byCard = await confirmed(await orders.saveDraft(ws, input: input(PaymentMethod.card)));
    expect(await invoiced(byCard), 'card');
    final unsaid = await confirmed(await orders.saveDraft(ws, input: input(null)));
    expect(await invoiced(unsaid), '');

    final amended = await confirmed(await orders.saveDraft(ws, input: input(PaymentMethod.card)));
    await orders.prepareInvoice(ws, amended, serviceDate: day, dueOn: day.add(const Duration(days: 14)));
    final open = await orders.amend(ws, amended);
    await confirmed(await orders.saveDraft(ws,
        input: input(PaymentMethod.twint), orderId: amended, expectedVersion: open.version));
    expect(await invoiced(amended), 'twint');
  });
}
