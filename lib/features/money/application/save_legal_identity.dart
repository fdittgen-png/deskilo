// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1449 / #1234 — saving the legal identity is a decision about ORDER.
//
// One Save touches two aggregates that cannot be one transaction: the
// invoice PDF template, behind its own RPC, and the workspace's legal
// identity together with the statutory mentions, which are one row
// update (#1532).
//
// So one of the two can always fail alone, and which one is the rule:
//
//   the template goes FIRST, because a window saved without the
//   identity is a cosmetic choice the next Save repeats, while an
//   identity saved without its mentions is an invoice that contradicts
//   itself — the worst shape a partial save takes, because it is
//   silent, legal, and found by a customer or an auditor rather than by
//   the person who pressed the button.
//
// It lived in `_save` on the screen, where the only way to exercise it
// was to pump a widget. ADR 0024's shape, like `Payments` beside it:
// a class with its repositories handed in, behind a provider, so the
// screen asks for the decision instead of resolving the repositories
// and performing it.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;

import '../../workspace/domain/workspace_repository.dart';
import '../domain/accounting_journals.dart';
import '../domain/address_window.dart';
import '../domain/design_part.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_template_repository.dart';
import '../domain/tax_reporting_repository.dart';
import 'save_designs.dart';

/// Everything one Save of the legal identity carries.
///
/// A record rather than fourteen parameters, like `book_seat.dart`'s
/// request: the screen holds a controller per field, and the command
/// should not grow an argument each time the form does.
typedef LegalIdentityRequest = ({
  String workspaceId,
  String vatRegime,
  String vatId,
  String legalId,
  String taxExemptionReason,
  String street,
  String city,
  String postalCode,
  String vatAccount,
  Map<String, Object?> invoiceLegal,

  /// The envelope window, which lives in the document template rather
  /// than on the workspace row.
  AddressWindow? addressWindow,
});

/// The legal identity of the workspace, as one decision.
class LegalIdentity {
  const LegalIdentity(this._templates, this._workspace, this._taxes);

  final ReportTemplateRepository _templates;
  final WorkspaceRepository _workspace;
  final TaxReportingRepository _taxes;

  /// Writes the template when its window changed, then the identity and
  /// its mentions.
  ///
  /// [currentTemplate] is the template the page showed, or null when it
  /// could not be read. It only answers whether the person moved the
  /// window: without it, or with the window of the request, no design is
  /// written. A moved window goes into the designs as they are stored now
  /// ([SaveDesigns]), so a design saved from the report editor while the
  /// page was open stays. A null window in the request follows the country,
  /// and clears a stored one. When somebody else moved the window since the
  /// page showed it, a ValuesChangedMeanwhile says so and nothing is saved.
  ///
  /// A business that has no VAT rate gets [usualRates], whatever it answers:
  /// one that charges no VAT still buys with VAT.
  ///
  /// Throws whatever the repositories throw: the caller reports it. What
  /// this owns is the ORDER, and the guarantee that comes with it — when
  /// the identity write fails, the only thing left behind is a window.
  Future<void> save(
    LegalIdentityRequest request, {
    required InvoicePdfTemplate? currentTemplate,
    List<VatRate> usualRates = const [],
  }) async {
    if (currentTemplate != null &&
        currentTemplate.addressWindow != request.addressWindow) {
      await SaveDesigns(_templates)(
        request.workspaceId,
        DesignEdit(
          opened: currentTemplate,
          parts: {const DesignPart.addressWindow()},
          change: (stored) => stored.copyWith(addressWindow: () => request.addressWindow),
        ),
      );
    }
    // Before the identity: rates alone change no document, while a business that charges VAT without one can issue none.
    if (usualRates.isNotEmpty && (await _taxes.fetchVatRates(request.workspaceId)).isEmpty) {
      await _taxes.setVatRates(request.workspaceId, usualRates);
    }
    await _workspace.setLegalIdentity(
      request.workspaceId,
      vatRegime: request.vatRegime,
      vatId: request.vatId,
      legalId: request.legalId,
      taxExemptionReason: request.taxExemptionReason,
      street: request.street,
      city: request.city,
      postalCode: request.postalCode,
      vatAccount: request.vatAccount,
      invoiceLegal: request.invoiceLegal,
    );
  }

  /// #3470 — keeps the business's accounting journals for [workspaceId]; the
  /// country add-on's own are kept as none, so the business keeps following
  /// the defaults. Null once kept, else why the server did not keep them.
  Future<({String problem, String role, bool notAllowed})?> saveJournals(
    String workspaceId,
    FecJournals journals,
  ) => _workspace.setAccountingJournals(
    workspaceId,
    journals == accountingJournalsOf(const {}) ? const {} : journals.toJson(),
  );
}
