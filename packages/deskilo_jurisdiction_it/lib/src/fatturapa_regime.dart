// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax regime of the seller (RegimeFiscale, 1.2.1.8), in the codes of the format.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// The ordinary regime.
const _ordinary = 'RF01';

/// VAT that is settled when it is paid (IVA per cassa).
const _cash = 'RF17';

/// The flat-rate regime (regime forfetario), the Italian reading of a seller that charges no VAT.
const _flatRate = 'RF19';

/// The regime the seller of [document] had when it was issued.
String fatturaPaRegime(InvoiceDocumentContext document) => switch (document) {
  InvoiceDocumentContext(sellerVatRegistered: false) => _flatRate,
  InvoiceDocumentContext(sellerCashAccounting: true) => _cash,
  _ => _ordinary,
};
