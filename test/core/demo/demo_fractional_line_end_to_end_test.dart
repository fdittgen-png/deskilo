// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 (leaf 6) -- one fractional line, end to end, in the reference Demo:
// Kessler Conseil, the French freelancer, enters 1.5 h at 80.00 net in the
// line editor; the Demo's own commands preview and issue it; the PDF's data
// and the PDF itself, the CII a Factur-X embeds and the UBL state the same
// 1.5 h and the same 120.00 / 24.00 / 144.00; a credit note credits 0.5 h of
// that line and states 0.5 h and 40.00, citing the invoice and its line; and a
// change of the business's tax rate after the issue leaves the issued invoice
// and every document of it as they were. Dates come from the Demo's clock.
import 'dart:typed_data';

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/application/issue_standalone_invoice.dart';
import 'package:deskilo/features/money/domain/credit_note_refusal.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_factur_x_xml.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_line_measure.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/document_words.dart';
import '../../helpers/pdf_geometry.dart';
import '../../helpers/real_async.dart';

const _ws = demoFreelancerSpaceId;

String _one(XmlNode d, String name) =>
    d.findAllElements(name, namespace: '*').first.innerText;

String? _attr(XmlNode d, String name, String attribute) =>
    d.findAllElements(name, namespace: '*').first.getAttribute(attribute);

void main() {
  testWidgets('1.5 h at 80.00: editor, issue, PDF, CII, UBL and a 0.5 h credit '
      'agree, and a later tax change leaves them as issued', (tester) async {
    final fixture = DemoFixture.build();
    late ProviderContainer container;
    late Workspace workspace;
    // The Demo runs on real time: its container is made and its business opened outside the test's fake clock, so
    // what it starts keeps running (a provider first read under the fake clock never resolves in real time).
    await tester.runAsync(() async {
      container = ProviderContainer(overrides: demoOverrides(fixture))
        ..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      container.read(activeWorkspaceIdProvider.notifier).activate(_ws);
      workspace = (await container.read(currentWorkspaceProvider.future))!;
      // the Demo seeds its archive after the space opens: wait for it, so no
      // seeding lands between the issue and the reading of its invoice
      await untilReal(
        () async =>
            (await container.read(invoiceQueriesProvider).fetchInvoices(_ws))
                .isNotEmpty,
        what: 'the demo archive',
      );
      // the business's context (its tax reference, which picks the document
      // language) is ready on every screen that writes a document
      container.listen(readyWorkspaceContextProvider, (_, _) {});
      await untilReal(
        () => container.read(readyWorkspaceContextProvider) != null,
        what: 'the business context',
      );
    });
    addTearDown(() => container.dispose());
    final form = StandaloneLineForm(
      from: const StandaloneLine(
        description: '',
        quantity: '',
        unitCode: 'hour',
        unitLabel: 'h',
        unEceCode: 'HUR',
        unitPrice: '',
      ),
    );
    late BuildContext context;
    late WidgetRef ref;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer(
                builder: (c, r, _) {
                  context = c;
                  ref = r;
                  return StandaloneLineEditor(
                    index: 0,
                    form: form,
                    rates: const [],
                    onChanged: () {},
                    onRemove: null,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // ── 1. the editor: what the person types is what the draft holds ──
    await tester.enterText(
      find.byKey(const ValueKey('standalone-line-0-description')),
      'Consulting',
    );
    await tester.enterText(
      find.byKey(const ValueKey('standalone-line-0-quantity')),
      '1.5',
    );
    await tester.enterText(
      find.byKey(const ValueKey('standalone-line-0-price')),
      '80',
    );
    await tester.pump();
    final entered = form.toLine(context);
    expect(
      [
        entered.quantity,
        entered.unitCode,
        entered.unEceCode,
        entered.unitPrice,
      ],
      ['1.5', 'hour', 'HUR', '80'],
    );

    late Invoice invoice;
    late Invoice credit;
    late List<Invoice> all;
    late PreviewedDocument preview;
    late CommandOutcome<StandaloneIssued> over;
    Uint8List? pdf;
    await tester.runAsync(() async {
      final members = await container.read(workspaceMembersProvider.future);
      final customer = members.firstWhere((m) => !m.isKiosk && !m.isOwner).id;

      // ── 2. preview and issue, through the Demo's commands ──
      final commands = container.read(standaloneInvoiceCommandsProvider);
      final saved = await commands.saveDraft(
        workspaceId: _ws,
        draft: StandaloneDraft(
          subjectMemberId: customer,
          serviceDate: fixture.seededAt,
          dueOn: fixture.seededAt.add(const Duration(days: 30)),
          lines: [entered],
        ),
      );
      preview = await commands.preview(
        workspaceId: _ws,
        draftId: saved.draftId,
        revision: saved.revision,
      );
      final issued = await container
          .read(standaloneIssuanceProvider)
          .issue(
            StandaloneIssueAttempt(
              workspaceId: _ws,
              draftId: saved.draftId,
              revision: saved.revision,
              requestId: 'e2e-4162',
            ),
          );
      final id = (issued as CommandDone<StandaloneIssued>).value.invoiceId;
      final queries = container.read(invoiceQueriesProvider);
      invoice = (await queries.fetchInvoices(_ws))
          .firstWhere((i) => i.id == id);

      // ── 5. the correction: 0.5 h of that line ──
      final line = creditableLines(invoice, [invoice]).single;
      final issuance = container.read(creditNoteIssuanceProvider);
      final credited = await issuance.issue(
        CreditNoteAttempt(
          workspaceId: _ws,
          invoiceId: invoice.id,
          requestId: 'e2e-4162-credit',
          lines: [(lineId: line.lineId, quantity: '0.5')],
        ),
      );
      over = await issuance.issue(
        CreditNoteAttempt(
          workspaceId: _ws,
          invoiceId: invoice.id,
          requestId: 'e2e-4162-over',
          lines: [(lineId: line.lineId, quantity: '1.5')],
        ),
      );
      all = await queries.fetchInvoices(_ws);
      credit = all.firstWhere(
        (i) =>
            i.id == (credited as CommandDone<StandaloneIssued>).value.invoiceId,
      );
      container.invalidate(invoicesProvider);
      await container.read(invoicesProvider.future);

      // ── 3. the PDF itself ──
      final file = await buildInvoicePdfFile(
        context,
        invoice,
        InvoicePdfFileOptions(
          reference: ActiveTaxReference.current,
          workspace: workspace,
        ),
      );
      pdf = Uint8List.fromList(file.bytes);
    });

    expect(preview.missing, isEmpty);
    expect(preview.lines.single.quantityText, '1.5');
    expect(preview.totalCents, 14400);
    final sold = invoice.lines.single;
    final facts = sold.exactFacts!;
    expect(
      [facts.quantity.text, facts.unit.unEceCode, facts.unitPrice.amount.text],
      ['1.5', 'HUR', '80'],
    );
    expect(
      [
        facts.amounts.netMinor,
        facts.amounts.taxMinor,
        facts.amounts.grossMinor,
      ],
      [12000, 2400, 14400],
    );
    expect(invoice.totalCents, 14400);
    expect(
      invoice.dueOn,
      fixture.seededAt.add(const Duration(days: 30)),
      reason: 'the due date is frozen at issue',
    );
    expect(
      [
        for (final t in invoice.vatTotals)
          [t.percent, t.netCents, t.vatCents, t.grossCents],
      ],
      [
        [20, 12000, 2400, 14400],
      ],
    );
    expect(
      invoiceLineMeasureText(AppLocalizationsEn(), sold, const AppFormat(locale: 'en', currencyCode: 'EUR')),
      '1.5 hours at 80.00 EUR',
    );

    // ── 3. the PDF: its data states the measure and the amounts, and it prints ──
    final strings = documentWords(
      invoiceDocumentLocaleOf(
        invoice,
        country: workspace.countryCode,
        locale: workspace.defaultLocale,
        reference: ActiveTaxReference.current,
      ),
    );
    Map<String, Object?> dataOf(Invoice i) => invoiceReportData(
      strings,
      i,
      workspace: workspace,
      reference: ActiveTaxReference.current,
      proforma: false,
      copy: false,
    );
    final data = dataOf(invoice);
    final printed = (data['lines']! as List).single as Map;
    // in the document's language, French
    expect(printed['qty'], '1,5 heures');
    expect('${printed['unit_price']}', matches(RegExp(r'^80,00\s€$')));
    expect('${data['net_total']}', contains('120'));
    expect('${data['vat_total']}', contains('24'));
    expect(pdf, isNotNull);
    expect(
      textPositions(pdf!).any((i) => i.page == 1),
      isTrue,
      reason: 'the PDF prints its first page',
    );

    // ── 4. the structured invoices: the CII a Factur-X embeds, and the UBL ──
    final seller = sellerOf(invoice, workspace);
    final buyer = buyerOf(invoice, workspace);
    Future<String> cii(Invoice i) => facturXmlOf(
      ref,
      i,
      seller: sellerOf(i, workspace),
      buyer: buyerOf(i, workspace),
      iban: workspaceIban(workspace),
      reference: ActiveTaxReference.current,
    );
    String ubl(Invoice i) => buildChannelEInvoiceXml(
      EInvoiceFormat.en16931Ubl,
      EInvoiceInput(
        paymentReferenceRules: installedPaymentReferenceRules,
        nationalRules: installedNationalInvoiceRules,
        invoice: i,
        seller: sellerOf(i, workspace),
        buyer: buyerOf(i, workspace),
        iban: workspaceIban(workspace),
        lineText: (line) => invoiceLineTextFor(
          strings,
          i,
          line,
          liveAssociation: container.read(sellerIsAssociationProvider),
        ),
        reference: ActiveTaxReference.current,
        preceding: precedingInvoiceOf(i, all),
        creditedLineNote: strings.creditedLine,
      ),
    );
    expect(seller.country, 'FR');
    expect(buyer.name, isNotEmpty);
    final c = XmlDocument.parse(await cii(invoice));
    expect(_one(c, 'BilledQuantity'), '1.5');
    expect(_attr(c, 'BilledQuantity', 'unitCode'), 'HUR');
    expect(_one(c, 'ChargeAmount'), '80.00');
    expect(_one(c, 'LineTotalAmount'), '120.00');
    expect(_one(c, 'TaxTotalAmount'), '24.00');
    expect(_one(c, 'DuePayableAmount'), '144.00');
    final u = XmlDocument.parse(ubl(invoice));
    expect(_one(u, 'InvoicedQuantity'), '1.5');
    expect(_attr(u, 'InvoicedQuantity', 'unitCode'), 'HUR');
    expect(_one(u, 'PriceAmount'), '80.00');
    expect(_one(u, 'LineExtensionAmount'), '120.00');
    expect(_one(u, 'PayableAmount'), '144.00');

    // ── 5. the credit note: 0.5 h of line 1, positive in the structured invoices ──
    final back = credit.lines.single.commercial! as CommercialLineV1;
    expect(credit.creditOfInvoiceId, invoice.id);
    expect(back.creditsLineId, facts.lineId);
    expect(back.quantity.text, '0.5');
    expect([back.amounts.netMinor, back.amounts.grossMinor], [-4000, -4800]);
    expect(credit.totalCents, -4800);
    expect(
      [
        for (final t in credit.vatTotals)
          [t.percent, t.netCents, t.vatCents, t.grossCents],
      ],
      [
        [20, -4000, -800, -4800],
      ],
    );
    expect(
      credit.dueOn,
      isNotNull,
      reason: 'a credit note is due the day it is issued',
    );
    final cc = XmlDocument.parse(await cii(credit));
    expect(_one(cc, 'TypeCode'), '381');
    expect(_one(cc, 'BilledQuantity'), '0.5');
    expect(_one(cc, 'LineTotalAmount'), '40.00');
    expect(_one(cc, 'DuePayableAmount'), '48.00');
    expect(
      _one(
        cc.findAllElements('ExchangedDocument', namespace: '*').single,
        'ID',
      ),
      credit.number,
    );
    expect(
      cc
          .findAllElements('InvoiceReferencedDocument', namespace: '*')
          .single
          .innerText,
      contains(invoice.number),
    );
    expect(_one(cc, 'Content'), strings.creditedLine(1, invoice.number));
    final uc = XmlDocument.parse(ubl(credit));
    expect(uc.rootElement.name.local, 'CreditNote');
    expect(_one(uc, 'CreditedQuantity'), '0.5');
    expect(_one(uc, 'LineExtensionAmount'), '40.00');
    expect(_one(uc, 'PayableAmount'), '48.00');
    expect(
      _one(uc.findAllElements('BillingReference', namespace: '*').single, 'ID'),
      invoice.number,
    );
    expect(creditableLines(invoice, all).single.left.text, '1');
    expect(over, isA<CommandRefused<StandaloneIssued>>());
    expect(
      creditNoteRefusalOf((over as CommandRefused<StandaloneIssued>).refusal),
      CreditNoteRefusal.overLeft,
    );

    // ── 6. a later change of the business's tax rate leaves the issued invoice as it was ──
    final ciiBefore = await cii(invoice);
    final ublBefore = ubl(invoice);
    final dataBefore = dataOf(invoice).toString();
    final money = fixture.space(DemoSpaceKey.freelancer).money;
    money.vatRates = [
      for (final r in money.vatRates)
        VatRate(id: r.id, label: r.label, percent: 10, isDefault: r.isDefault),
    ];
    late Invoice reread;
    await tester.runAsync(() async {
      reread = (await container.read(invoiceQueriesProvider).fetchInvoices(_ws))
          .firstWhere((i) => i.id == invoice.id);
    });
    expect(reread.lines.single.exactFacts!.amounts.taxMinor, 2400);
    expect(reread.lines.single.vatPercent, 20);
    expect(await cii(reread), ciiBefore);
    expect(ubl(reread), ublBefore);
    expect(dataOf(reread).toString(), dataBefore);
  });
}
