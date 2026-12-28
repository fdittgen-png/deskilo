// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert' show utf8;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:meta/meta.dart';

import '../../../core/jurisdiction/jurisdiction_resolver.dart';
import '../../../core/trace/referenced_invoice_unknown.dart';
import 'jurisdiction/installed_invoice_profiles.dart';
import 'jurisdiction/invoice_document_context_builder.dart';

/// #2358 — the XML a channel receives, in the syntax it wants: a Peppol
/// access point the Peppol BIS UBL, the SdI the FatturaPA, KSeF the
/// FA(3), RO e-Factura the CIUS-RO UBL, a French accredited platform the
/// EN 16931 CII. The caller hands in what the download uses (the line
/// wording, the due date and the terms frozen with the invoice), so the
/// document that leaves and the one the user can save never disagree.
///
/// [EInvoiceFormat.facturX] is a PDF, built by the PDF pipeline; asking
/// for it here is a programming error.
String buildChannelEInvoiceXml(
  EInvoiceFormat format,
  EInvoiceInput input, {

  /// The installed invoice profiles; a test passes a composition without one
  /// (a retired country) to prove the rest keeps working (#3338).
  List<InvoiceProfileContribution>? profiles,

  /// The issue date of the invoice a correction corrects (KSeF states it).
  DateTime? correctedIssuedAt,

  /// The day the file is made (ISO), in the business's time zone: a code that is new in a format waits for its day.
  String madeOn = '',
}) => switch (format) {
  EInvoiceFormat.facturX => throw ArgumentError.value(
    format,
    'format',
    'Factur-X is a PDF',
  ),
  EInvoiceFormat.verifactu => throw ArgumentError.value(
    format,
    'format',
    'a Verifactu record is built by the Spanish add-on, from a preview',
  ),
  EInvoiceFormat.en16931Cii => buildInvoiceCii(input),
  EInvoiceFormat.fatturaPa => _viaProfile(
    format,
    input,
    profiles ?? installedInvoiceProfiles,
    madeOn: madeOn,
  ),
  EInvoiceFormat.ksefFa3 => _viaProfile(
    format,
    input,
    profiles ?? installedInvoiceProfiles,
    correctedIssuedAt: correctedIssuedAt,
  ),
  EInvoiceFormat.en16931Ubl ||
  EInvoiceFormat.peppolBis ||
  EInvoiceFormat.xrechnung ||
  EInvoiceFormat.ciusRo => buildInvoiceUbl(
    input,
    profile: format.ublProfile ?? UblProfile.en16931,
  ),
};

/// The document of [format] from the installed invoice profile that renders
/// it: the same bytes the builder in the application wrote before it moved.
/// A format with no profile is a programming error here (the composition is
/// compiled in), never a fallback.
String _viaProfile(
  EInvoiceFormat format,
  EInvoiceInput input,
  List<InvoiceProfileContribution> installed, {
  String madeOn = '',
  DateTime? correctedIssuedAt,
}) {
  final resolution = resolveInvoiceProfile(format.name, installed);
  final profile = switch (resolution) {
    ResolvedProfile(:final profile) => profile,
    RefusedProfile(:final kind) => throw StateError(
      'no invoice profile for ${format.name}: ${kind.name}',
    ),
  };
  final checked = profile.validate(
    invoiceDocumentContextOf(input, madeOn: madeOn, correctedIssuedAt: correctedIssuedAt),
  );
  final document = checked.document;
  if (document == null) {
    throw StateError(
      'the ${format.name} profile refused the document: '
      '${checked.result.codes.join(', ')}',
    );
  }
  return utf8.decode(profile.build(document).bytes);
}

/// The issue date of the invoice [invoice] corrects, found among [all] by the
/// technical reference it carries; null when it corrects none or the original
/// is not among them (a profile then states the correction's own date).
@visibleForTesting
DateTime? correctedIssuedAtOf(Invoice invoice, Iterable<Invoice> all) {
  final corrected = invoice.replacesInvoiceId;
  if (corrected == null) return null;
  for (final candidate in all) {
    if (candidate.id == corrected) return candidate.issuedAt;
  }
  return null;
}

/// [correctedIssuedAtOf] for a send: only a KSeF correction states the date
/// of the invoice it corrects, so only then is the [archive] asked. Any other
/// send never waits for it (an archive still loading, or failing, must not
/// hold back an ordinary UBL, CII or FatturaPA file).
Future<DateTime?> correctedIssuedAtForSend(
  EInvoiceFormat format,
  Invoice invoice,
  Future<List<Invoice>> Function() archive,
) async {
  if (format != EInvoiceFormat.ksefFa3 || invoice.replacesInvoiceId == null) {
    return null;
  }
  return correctedIssuedAtOf(invoice, await archive());
}

/// #4558 -- BG-3 of [invoice]: the invoice a credit note credits, found among
/// [all] (every invoice of the workspace, read whole); null for any other
/// document, which never needs [all]. A credit note whose credited invoice is
/// not there, or whose invoices were not read ([all] null), is refused with
/// [ReferencedInvoiceUnknown]: its XML is never made without the reference.
PrecedingInvoice? precedingInvoiceOf(Invoice invoice, Iterable<Invoice>? all) {
  final credited = invoice.creditOfInvoiceId;
  return credited == null ? null : _referencedIn(all, credited);
}

/// The invoice [id] among [all] as a later document cites it; refused with
/// [ReferencedInvoiceUnknown] when it is not there.
PrecedingInvoice _referencedIn(Iterable<Invoice>? all, String id) {
  for (final candidate in all ?? const <Invoice>[]) {
    if (candidate.id == id) return PrecedingInvoice.of(candidate);
  }
  throw ReferencedInvoiceUnknown(id);
}

/// BG-3 of a final invoice: the deposit invoices it takes off, found among
/// [all]; empty for any other document. One that is not there is refused as
/// the invoice of a credit note is.
List<PrecedingInvoice> depositInvoicesOf(Invoice invoice, Iterable<Invoice>? all) => [
  for (final id in invoice.deductedInvoiceIds) _referencedIn(all, id),
];

/// [depositInvoicesOf] for an action that may wait: only a final invoice that
/// takes a deposit off asks the [archive].
Future<List<PrecedingInvoice>> depositInvoicesForSend(
  Invoice invoice,
  Future<List<Invoice>> Function() archive,
) async => invoice.deductedInvoiceIds.isEmpty ? const [] : depositInvoicesOf(invoice, await archive());

/// [precedingInvoiceOf] for an action that may wait: only a credit note asks
/// the [archive], so an ordinary invoice never waits for it.
Future<PrecedingInvoice?> precedingInvoiceForSend(
  Invoice invoice,
  Future<List<Invoice>> Function() archive,
) async => invoice.creditOfInvoiceId == null
    ? null
    : precedingInvoiceOf(invoice, await archive());
