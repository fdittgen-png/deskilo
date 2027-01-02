// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a business sells as a company or as an association while nobody has said so.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceLegal;

import '../../../core/jurisdiction/installed_legal_forms.dart';

/// The seller kind (`invoice_legal.seller_kind`) of a business in [country]: the [stored] one, else what its picked legal form
/// [legalFormCode] is, else an association where the business says it is one ([associationBusiness]). Empty for a company.
String presetSellerKind({
  required String stored,
  required String country,
  required String legalFormCode,
  required bool associationBusiness,
}) {
  if (stored.isNotEmpty) return stored;
  final form = installedLegalForms(country).where((f) => f.code == legalFormCode).firstOrNull;
  return (form?.association ?? associationBusiness) ? InvoiceLegal.associationKind : '';
}
