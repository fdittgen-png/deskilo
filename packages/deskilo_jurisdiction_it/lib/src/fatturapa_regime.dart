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

/// The flat-rate regime of associations (art. 86 D.Lgs. 117/2017), new in version 1.5 of the format.
const _associations = 'RF21';

/// The first day the exchange system accepts [_associations]; the schema before it refuses the code.
const _associationsFrom = '2027-01-11';

/// The regime the seller of [document] had when it was issued. An association under art. 86 is stated as on the flat rate
/// until the day the format has a code for it; a file that does not say when it is made is written as before that day.
String fatturaPaRegime(InvoiceDocumentContext document) => switch (document) {
  InvoiceDocumentContext(sellerVatRegistered: false, sellerFlatRate: 'associations', :final madeOn)
      when madeOn.compareTo(_associationsFrom) >= 0 =>
    _associations,
  InvoiceDocumentContext(sellerVatRegistered: false) => _flatRate,
  InvoiceDocumentContext(sellerCashAccounting: true) => _cash,
  _ => _ordinary,
};
