// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// #2358 — the sample file each format is validated as, by
/// tool/einvoice/validate.sh (see einvoice_validation.dart).
const Map<EInvoiceFormat, String> eInvoiceSampleFiles = {
  EInvoiceFormat.facturX: 'factur-x.pdf',
  EInvoiceFormat.en16931Ubl: 'en16931-ubl.xml',
  EInvoiceFormat.en16931Cii: 'en16931-cii.xml',
  EInvoiceFormat.peppolBis: 'peppol-bis.xml',
  EInvoiceFormat.xrechnung: 'xrechnung.xml',
  EInvoiceFormat.ciusRo: 'cius-ro.xml',
  EInvoiceFormat.fatturaPa: 'fatturapa.xml',
  EInvoiceFormat.ksefFa3: 'ksef-fa3.xml',
};

/// The French sample whose buyer has no identifier.
const refusedWithoutBuyerId = 'refused-factur-x-buyer.pdf';

/// The samples a validator must refuse, each with the rule it breaks: a
/// validator that has only ever accepted proves nothing.
///
/// The VAT total of each differs from its breakdown; a schema computes
/// nothing, so its sample lacks the VAT amount.
const Map<String, String> refusedEInvoiceSamples = {
  'refused-en16931-ubl.xml': 'BR-CO-14',
  'refused-en16931-cii.xml': 'BR-CO-14',
  'refused-xrechnung.xml': 'BR-CO-14',
  'refused-peppol-bis.xml': 'BR-CO-14',
  'refused-cius-ro.xml': 'BR-CO-14',
  'refused-factur-x.pdf': 'BR-CO-14',
  refusedWithoutBuyerId: 'BR-FR-12',
  'refused-fatturapa.xml': 'Imposta',
  'refused-ksef-fa3.xml': 'P_14_1',
};
