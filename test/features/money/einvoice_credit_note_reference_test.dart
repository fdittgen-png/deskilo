// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A3 -- a credit note of an issued invoice cites the invoice it credits
// (BG-3): its number (BT-25) and issue date (BT-26), in the CII and in the
// UBL, beside the credit-note type code 381. Without that reference neither
// builder writes it, the app refuses it in words when the credited invoice was
// not read, and an ordinary invoice never waits for the archive.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/referenced_invoice_unknown.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/pump_app.dart';

const _seller = InvoiceParty(
  name: 'pezenas1',
  street: '2 Place du Marché',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR12812345678',
  legalId: '812345678',
  vatRegime: 'vat_registered',
);

const _buyer = InvoiceParty(
  name: 'Ana Martin',
  street: '1 Rue Test',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
);

Invoice _invoice({
  required String id,
  required String number,
  required int cents,
  DateTime? issuedAt,
  String? creditOf,
  String replacesNumber = '',
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: number,
  issuedAt: issuedAt ?? DateTime(2026, 12, 4),
  title: 'Mugs',
  lines: [
    InvoiceLine(
      kind: 'goods',
      label: 'Mugs',
      amountCents: cents,
      vatPercent: 20,
    ),
  ],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '1 Rue Test',
  workspaceName: 'pezenas1',
  workspaceAddress: '2 Place du Marché',
  issuerName: 'Flo',
  signature: 'f' * 64,
  source: 'standalone',
  creditOfInvoiceId: creditOf,
  replacesNumber: replacesNumber,
);

final _sale = _invoice(
  id: 'inv-1',
  number: 'F-2026-0042',
  cents: 3600,
  issuedAt: DateTime(2026, 11, 30),
);

final _credit = _invoice(
  id: 'cn-1',
  number: 'AV-2026-0001',
  cents: -1200,
  creditOf: 'inv-1',
);

final _cited = PrecedingInvoice(
  number: 'F-2026-0042',
  issuedAt: DateTime(2026, 11, 30),
);

EInvoiceInput _input(Invoice invoice, {PrecedingInvoice? preceding}) =>
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      seller: _seller,
      buyer: _buyer,
      lineText: (line) => invoiceLineText(const ReportStrings(), line),
      reference: ActiveTaxReference.current,
      preceding: preceding,
    );

XmlElement _one(XmlDocument d, String name) => d.findAllElements(name).single;

void main() {
  group('the CII of a credit note', () {
    test('is a 381 that cites the credited invoice by number and date', () {
      final d = XmlDocument.parse(
        buildInvoiceCii(_input(_credit, preceding: _cited)),
      );
      expect(
        _one(
          d,
          'rsm:ExchangedDocument',
        ).findElements('ram:TypeCode').single.innerText,
        '381',
      );
      final cited = _one(d, 'ram:InvoiceReferencedDocument');
      expect(
        cited.findElements('ram:IssuerAssignedID').single.innerText,
        'F-2026-0042',
      );
      final date = cited
          .findElements('ram:FormattedIssueDateTime')
          .single
          .findElements('qdt:DateTimeString')
          .single;
      expect(date.getAttribute('format'), '102');
      expect(date.innerText, '20261130');
      expect(
        date.namespaceUri,
        'urn:un:unece:uncefact:data:standard:QualifiedDataType:100',
      );
    });

    test('is never written without the invoice it credits', () {
      expect(() => buildInvoiceCii(_input(_credit)), throwsArgumentError);
    });

    test('a replacement still names the invoice it replaces, as before', () {
      final d = XmlDocument.parse(
        buildInvoiceCii(
          _input(
            _invoice(
              id: 'inv-2',
              number: 'F-2026-0043',
              cents: 3600,
              replacesNumber: 'F-2026-0042',
            ),
          ),
        ),
      );
      final cited = _one(d, 'ram:InvoiceReferencedDocument');
      expect(
        cited.findElements('ram:IssuerAssignedID').single.innerText,
        'F-2026-0042',
      );
      expect(cited.findElements('ram:FormattedIssueDateTime'), isEmpty);
    });
  });

  group('the UBL of a credit note', () {
    test(
      'is a CreditNote 381 whose billing reference cites the credited invoice',
      () {
        final d = XmlDocument.parse(
          buildInvoiceUbl(_input(_credit, preceding: _cited)),
        );
        expect(d.rootElement.localName, 'CreditNote');
        expect(_one(d, 'cbc:CreditNoteTypeCode').innerText, '381');
        final cited = _one(d, 'cac:InvoiceDocumentReference');
        expect(cited.findElements('cbc:ID').single.innerText, 'F-2026-0042');
        expect(
          cited.findElements('cbc:IssueDate').single.innerText,
          '2026-11-30',
        );
      },
    );

    test('is never written without the invoice it credits', () {
      expect(() => buildInvoiceUbl(_input(_credit)), throwsArgumentError);
    });

    test('a replacement still names the invoice it replaces, as before', () {
      final d = XmlDocument.parse(
        buildInvoiceUbl(
          _input(
            _invoice(
              id: 'inv-2',
              number: 'F-2026-0043',
              cents: 3600,
              replacesNumber: 'F-2026-0042',
            ),
          ),
        ),
      );
      final cited = _one(d, 'cac:InvoiceDocumentReference');
      expect(cited.findElements('cbc:ID').single.innerText, 'F-2026-0042');
      expect(cited.findElements('cbc:IssueDate'), isEmpty);
    });
  });

  group('the credited invoice the app cites', () {
    test('is found among the invoices read, with its number and date', () {
      final cited = precedingInvoiceOf(_credit, [_credit, _sale])!;
      expect(cited.number, 'F-2026-0042');
      expect(cited.issuedAt, DateTime(2026, 11, 30));
    });

    test('an ordinary invoice cites none, whatever was read', () {
      expect(precedingInvoiceOf(_sale, null), isNull);
    });

    test('a credit note whose credited invoice was not read is refused', () {
      expect(
        () => precedingInvoiceOf(_credit, [_credit]),
        throwsA(isA<ReferencedInvoiceUnknown>()),
      );
      expect(
        () => precedingInvoiceOf(_credit, null),
        throwsA(isA<ReferencedInvoiceUnknown>()),
      );
    });

    test(
      'an ordinary send never asks the archive; a credit note does',
      () async {
        var asked = 0;
        Future<List<Invoice>> archive() async {
          asked++;
          return [_credit, _sale];
        }

        expect(await precedingInvoiceForSend(_sale, archive), isNull);
        expect(asked, 0);
        expect(
          (await precedingInvoiceForSend(_credit, archive))!.number,
          'F-2026-0042',
        );
        expect(asked, 1);
      },
    );
  });

  testWidgets(
    'a guarded action that cannot cite the credited invoice says so',
    (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              key: const ValueKey('go'),
              onPressed: () => runGuarded(
                context,
                domain: 'money',
                message: 'e-invoice export failed',
                errorText: 'generic',
                action: () async =>
                    throw const ReferencedInvoiceUnknown('inv-1'),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(
        (snack.content as Text).data,
        'The invoice this credit note credits could not be read, so its e-invoice was not made. Open the invoices again and retry.',
      );
    },
  );
}
