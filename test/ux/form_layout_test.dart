// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3782 — the layout of a form, measured: no field touches another (label,
// input and helper as the decorator draws them) and no label, helper or error
// is cut. The guard bites on planted forms; then it runs over the forms of
// [_openers] at 390, 768, 1024 and 1440 in the five languages.
//
// A form joins the measured list with one line in [_openers]: its name and
// a function that opens it from a context under the providers of [_scope]
// (add an override there if it needs one). The forms not yet measured are
// counted by the static net in test/lint/form_gap_test.dart, which only
// falls.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/parties/party_values.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/billing_customer_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart' show CustomerGroup;
import 'package:deskilo/features/money/domain/charge_code.dart' show ChargeCode;
import 'package:deskilo/features/money/domain/customer_quote.dart' show CustomerQuote;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_obligation.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/sales_policy.dart' show SalesPolicy;
import 'package:deskilo/features/money/domain/standalone_invoice.dart' show StandaloneLine;
import 'package:deskilo/features/money/presentation/quotes/quote_conversion_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/charge_code_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_offset_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payment_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_dialogs.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart' show invoiceDueDaysProvider;
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/presentation/project_editor.dart';
import 'package:deskilo/features/workspace/presentation/widgets/site_edit_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_workspace_context.dart';
import 'experience_guards.dart';

/// What a reimbursement or an offset settles: one open supplier bill.
const _claim = PurchaseObligation(
  id: 'ob-1',
  purchaseId: 'purchase-1',
  creditorKind: CreditorKind.supplier,
  creditorId: 's-1',
  amountCents: 12050,
  currency: 'EUR',
  appliedCents: 0,
  remainingCents: 12050,
);

/// A business with an address, where a new customer, supplier or site starts.
const PostalAddress _home = (
  street: 'Via Brera 7',
  postalCode: '20121',
  city: 'Milano',
  country: 'IT',
  subdivision: 'MI',
);

/// Everything the form of a customer can offer, so all of its fields are measured.
const _mayAll = (
  change: true, capacity: true,
  vatLookup: true,
  paymentMethod: true,
  policies: {SalesPolicy.partialDelivery, SalesPolicy.deliveryCharges},
  groups: (groups: <CustomerGroup>[], failure: null),
);

/// The measured forms: a name, and how it opens.
final Map<String, void Function(BuildContext context)> _openers = {
  'customer': (c) => unawaited(
    showBillingCustomerSheet(
      c,
      commands: BillingCustomerCommands(FakeBillingCustomerRepository()),
      business: (id: 'ws', country: 'IT', byCode: null),
      may: _mayAll,
    ),
  ),
  'charge-code': (c) => unawaited(
    showChargeCodeSheet(
      c,
      workspaceId: 'ws',
      // every field: a rate of its own, by itself, free from an amount, in use or not
      code: const ChargeCode(id: 'c', code: 'FREIGHT', label: 'Freight', vatRateId: 'r', auto: true, amountMinor: 1500, freeFromMinor: 50000),
    ),
  ),
  'supplier': (c) => unawaited(
    showSupplierDialog(
      c,
      null,
      onSave: (_) async => null,
      reference: ActiveTaxReference.current,
      business: (country: 'IT', lookupWorkspaceId: 'ws', byCode: null),
    ),
  ),
  'site': (c) => unawaited(showSiteForm(c, site: null, workspaceId: 'ws', home: _home)),
  'invoice-from-quote': (c) => unawaited(QuoteConversion.show(c, workspaceId: 'ws', quote: _accepted)),
  'project': (c) => unawaited(
    openProjectEditor(
      c,
      ProjectEditorRequest(
        workspaceId: 'ws',
        kind: ProjectKind.project,
        day: _today,
        scope: const ProjectEditorScope(
          book: ProjectBook(projects: [], entries: []),
        ),
      ),
    ),
  ),
  'purchase-bill': (c) => unawaited(showPurchaseBillDialog(c, 'ws')),
  'purchase-reimbursement': (c) =>
      unawaited(showReimbursementDialog(c, 'ws', _claim)),
  'purchase-offset': (c) => unawaited(showOffsetDialog(c, 'ws', _claim)),
};

/// What is pressed once a form is open, where a part of it shows only then: the invoice of a quote is checked first.
const _then = {'invoice-from-quote': 'quote-convert-check'};

/// The day every form opens on.
final _today = DateTime(2026, 5, 13);

/// The quotes of the business: the first one is accepted.
final _quotes = FakeCustomerQuoteRepository(clock: () => _today)
  ..seedSent(
    'ws',
    subjectId: 'c-1',
    lines: const [
      StandaloneLine(
        description: 'Consulting',
        quantity: '1.5',
        unitCode: 'hour',
        unitLabel: 'h',
        unEceCode: 'HUR',
        unitPrice: '80',
      ),
    ],
    issuedOn: DateTime(2026, 5, 8),
    validUntil: DateTime(2026, 6, 8),
  )
  ..seedAccepted('ws', 0, decidedOn: DateTime(2026, 5, 12));

/// The accepted quote, as the repository answers it.
late CustomerQuote _accepted;

/// The one form on screen: a dialog, or a task in the container its width asks for. A task that opens as a dialog is
/// found as the [Dialog] it is made of, not by its key as well, or its one window would count twice.
final _form = find.byWidgetPredicate(
  (w) => switch (w.key) {
    ValueKey<String>(value: 'task-sheet' || 'task-side-panel') => true,
    _ => w is Dialog,
  },
);

/// What is wrong with the form [form]: its fields' layout, and every cut text of it, its labels among them.
Set<String> _problems(WidgetTester tester, Finder form, [List<String>? details]) => {
  ...formLayoutProblems(tester, form: form, details: details),
  ...cutInformationProblems(details: details),
};

Future<Widget> _scope(Locale locale) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws', const SupplierDraft(name: 'Alpha'));
  final orders = FakePurchaseOrderRepository(
    suppliers: () => suppliers.suppliers,
    services: () => const [],
    now: () => DateTime(2026, 5, 13),
  );
  final o = await orders.save(
    'ws',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: const [
        PurchaseOrderLineDraft(
          description: 'Capsules',
          quantity: 100,
          unitPriceCents: 25,
        ),
      ],
    ),
  );
  await orders.markSent('ws', o.id, o.revision, 'sent');
  _accepted = await _quotes.quote('ws', _quotes.seededId('ws', 0));
  return ProviderScope(
    overrides: [
      purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
      // The order field shows, with its helper line.
      enabledFeatureKeysProvider.overrideWithValue({purchaseOrdersKey}),
      testReadyWorkspaceContext(),
      customerQuoteRepositoryProvider.overrideWithValue(_quotes),
      businessDayProvider.overrideWithValue(_today),
      billingCustomersProvider.overrideWith((ref, w) async => const []),
      invoiceDueDaysProvider.overrideWithValue(30),
      paymentTermProfilesOnProvider.overrideWithValue(false),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: SizedBox.expand()),
    ),
  );
}

Future<void> _plant(WidgetTester tester, Widget form) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SizedBox(width: 360, child: form)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('two fields without a gap fail', (tester) async {
    await _plant(
      tester,
      const Column(
        key: ValueKey('form'),
        children: [
          TextField(decoration: InputDecoration(labelText: 'One')),
          TextField(decoration: InputDecoration(labelText: 'Two')),
        ],
      ),
    );
    expect(
      formLayoutProblems(tester, form: find.byKey(const ValueKey('form'))),
      contains('fields without a gap'),
    );
  });

  testWidgets('a label cut with an ellipsis fails; one that is whole passes', (tester) async {
    for (final (label, cut) in [('Registration number of the establishment', true), ('City', false)]) {
      await _plant(
        tester,
        Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(
            key: const ValueKey('form'),
            width: 160,
            child: TextField(decoration: InputDecoration(labelText: label)),
          ),
        ),
      );
      expect(_problems(tester, find.byKey(const ValueKey('form'))), cut ? isNotEmpty : isEmpty, reason: label);
    }
  });

  testWidgets('a value wider than its field fails; a form taller than the '
      'window fails', (tester) async {
    await _plant(
      tester,
      Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          key: const ValueKey('form'),
          width: 80,
          child: TextField(
            controller: TextEditingController(text: '13/05/2026 09:30'),
          ),
        ),
      ),
    );
    expect(
      formLayoutProblems(tester, form: find.byKey(const ValueKey('form'))),
      contains('value cut'),
    );
    await _plant(
      tester,
      const OverflowBox(
        maxHeight: 2000,
        alignment: Alignment.topCenter,
        child: SizedBox(key: ValueKey('form'), height: 2000),
      ),
    );
    expect(
      formLayoutProblems(tester, form: find.byKey(const ValueKey('form'))),
      contains('form off the window'),
    );
  });

  testWidgets('a helper cut with an ellipsis fails; spaced fields with a '
      'helper that wraps pass', (tester) async {
    await _plant(
      tester,
      const Column(
        key: ValueKey('form'),
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: 'Order',
              helperText:
                  'The order this bill charges: its amounts and its '
                  'lines are taken over when you pick it.',
              helperMaxLines: 1,
            ),
          ),
        ],
      ),
    );
    expect(
      formLayoutProblems(tester, form: find.byKey(const ValueKey('form'))),
      contains('helper cut'),
    );
    await _plant(
      tester,
      const Column(
        key: ValueKey('form'),
        spacing: 12,
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: 'Order',
              helperText:
                  'The order this bill charges: its amounts and its '
                  'lines are taken over when you pick it.',
              helperMaxLines: 4,
            ),
          ),
          TextField(decoration: InputDecoration(labelText: 'Two')),
        ],
      ),
    );
    expect(
      formLayoutProblems(tester, form: find.byKey(const ValueKey('form'))),
      isEmpty,
    );
  });

  for (final MapEntry(key: name, value: open) in _openers.entries) {
    for (final size in const [
      Size(390, 844),
      Size(768, 1024),
      Size(1024, 768),
      Size(1440, 900),
    ]) {
      final width = size.width;
      for (final locale in AppLocalizations.supportedLocales) {
        testWidgets('$name at ${width.toInt()} in ${locale.languageCode}: '
            'no field touches another, no label or helper is cut', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(await _scope(locale));
          await tester.pumpAndSettle();
          open(tester.element(find.byType(Scaffold)));
          await tester.pumpAndSettle();
          if (_then[name] case final next?) {
            await tester.tap(find.byKey(ValueKey(next)));
            await tester.pumpAndSettle();
          }
          expect(_form, findsOneWidget);
          expect(tester.takeException(), isNull);
          final details = <String>[];
          expect(_problems(tester, _form, details), isEmpty, reason: details.join('\n'));
        });
      }
    }
  }
}
