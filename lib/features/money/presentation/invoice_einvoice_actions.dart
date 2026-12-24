// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the e-invoice side of the invoice actions: the gateway send and the
// export sheet with its Factur-X and UBL files. Split out of
// invoice_actions.dart (was invoice_actions_part1/2); same behaviour.
import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/files/file_names.dart';
import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/jurisdiction/installed_payment_slips.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/share/file_sharer.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/print_or_retry.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/channel_einvoice_xml.dart';
import '../domain/e_invoice_routing.dart';
import '../domain/einvoice_channel_check.dart';
import '../domain/einvoice_gateway.dart';
import '../domain/einvoice_mandates.dart';
import '../domain/einvoice_sent_from_stored.dart';
import '../domain/einvoice_validation.dart';
import '../domain/invoice_issuer_country.dart';
import '../domain/invoice_line_text.dart';
import '../providers/money_providers.dart';
import 'business_shown.dart';
import 'e_invoice_identity.dart';
import 'einvoice_submission_announce.dart';
import 'invoice_actions.dart'
    show requireWorkspaceTaxReference, workspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';
import 'invoice_original_document.dart';
import 'invoice_pdf_actions.dart';
import 'sent_invoice.dart';
import 'widgets/e_invoice_sheet.dart';
import 'widgets/einvoice_environment_picker.dart';
import 'widgets/einvoice_today_values.dart';
/// SENDS the invoice: builds the document in the syntax the channel
/// wants (#2358 — XML for a network, Factur-X for a person) and posts it
/// to the workspace's platform through the edge function, which holds the
/// credential and records the attempt (0073). The document that leaves is
/// built by the same builder as the download — no second truth. It leaves for
/// the business that issued [invoice], and only while that one is shown.
Future<void> sendEInvoice(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
  String environment = 'prod',
  String destination = 'government',
  String provider = 'generic',
}) async {
  final l10n = context.l10n;
  EInvoiceSubmission? result;
  final format = eInvoiceFormatFor(
    provider: provider,
    destination: destination,
    buyerEndpointScheme: buyer.endpointScheme,
  );
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'e-invoice submission failed',
    errorText:
        l10n.workspaceGenericError,
    action: () async {
      // what the document takes from the business is read next
      stopUnlessShown(ref, invoice.workspaceId);
      final ({List<int> bytes, String fileName}) file;
      if (format == EInvoiceFormat.facturX) {
        // #3853 — the stored original leaves, the same bytes as everywhere
        final flow = InvoiceDocumentFlow(context, ref);
        file = await flow.facturXFile(invoice, seller: seller, buyer: buyer, iban: iban);
      } else {
        file = await _channelXmlFile(ref, format, invoice, seller: seller, buyer: buyer, iban: iban);
      }
      if (file.fileName.isEmpty) return;
      stopUnlessShown(ref, invoice.workspaceId);
      result = await ref
          .read(eInvoiceTransmissionsProvider)
          .sendEInvoice(
            workspaceId: invoice.workspaceId,
            invoiceId: invoice.id,
            fileName: file.fileName,
            mimeType: format.mimeType,
            bytes: file.bytes,
            environment: environment,
            destination: destination,
            format: format.name,
            receiverScheme: buyer.endpointScheme,
            receiverId: buyer.endpointId,
          );
    },
  )) {
    return;
  }
  ref.invalidate(invoiceTransmissionsProvider);
  if (!context.mounted) return;
  final submission = result;
  if (submission == null) return;
  announceEInvoiceSubmission(context, submission, environment, destination);
}

/// #2358 — the network's own syntax, from the inputs the download uses;
/// #3850 — in the invoice's own language; #4558 — a credit note cites the
/// invoice it credits. Every input is read BEFORE the first await; only a
/// credit note (or a KSeF correction) waits for the archive.
Future<({List<int> bytes, String fileName})> _channelXmlFile(
  WidgetRef ref,
  EInvoiceFormat format,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
}) async {
  final said = documentStringsOf(invoiceDocumentLocale(ref, invoice))..ignore();
  final association = ref.read(sellerIsAssociationProvider);
  final archive = ref.read(invoicesProvider.future)..ignore();
  final dueDate = invoiceDueAt(ref, invoice);
  final terms = invoice.legalClauses?.clauses.paymentTerms ??
      memberTermsFor(ref, invoice.memberId)?.paymentTerms ??
      '';
  final reference = requireWorkspaceTaxReference(ref);
  final words = await said;
  final input = EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: seller,
    buyer: buyer,
    iban: iban,
    lineText: (line) =>
        invoiceLineTextFor(words, invoice, line, liveAssociation: association),
    dueDate: dueDate,
    paymentTerms: terms,
    reference: reference,
    preceding: await precedingInvoiceForSend(invoice, () => archive),
    creditedLineNote: words.creditedLine,
  );
  final xml = buildChannelEInvoiceXml(
    format,
    input,
    correctedIssuedAt: await correctedIssuedAtForSend(
      format,
      invoice,
      () => archive,
    ),
  );
  return (
    bytes: utf8.encode(xml),
    fileName: '${safeFileSlug('${format.name} ${invoice.number}')}.xml',
  );
}

/// EN 16931 e-invoice (0066/0069): the sheet first — WHERE the file has to
/// go in this country, and whether it would be ACCEPTED at all — then the
/// UBL 2.1 XML to Downloads or the share sheet.
Future<void> exportEInvoice(
  BuildContext context,
  WidgetRef ref,
  Invoice shown, {
  required String countryCode,
}) =>
    // #3742 — the document's policies are read first, under the print guard.
    printOrRetry(context, 'einvoice export', () async {
      await readDocumentPolicies(ref);
      if (!context.mounted) return;
    final invoice = await SentInvoice(context, ref).of(shown);
    if (invoice == null || !context.mounted) return;
    // Read once, before the sheet opens: the readiness verdict and the route
    // state this reference; without it the person is told, not left with a
    // dead tap (#3403).
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.accountingExportContextNotReady);
      return;
    }
    // Another business shown would judge the invoice by its own country and account.
    stopUnlessShown(ref, invoice.workspaceId);
    // #5291 -- the route of the country the invoice was issued from;
    // [countryCode] (the business's) only for one that stored none.
    final route = eInvoiceRouteFor(
      invoiceIssuerCountry(invoice, businessCountry: countryCode),
      reference: reference,
    );
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (route == null || workspace == null) return;
    // #4120 — the account the invoice stored, else today's, named below.
    final basis = await _sendBasis(ref, invoice.id);
    if (!context.mounted) return;
    stopUnlessShown(ref, invoice.workspaceId);
    // The invoice's own snapshot, or the live workspace identity for
    // pre-0069 documents (see sellerOf).
    final subject = (
      invoice: invoice,
      seller: sellerOf(invoice, workspace),
      buyer: buyerOf(invoice, workspace),
      liveSeller: workspaceParty(workspace),
      iban: basis.accountOr(workspaceIban(workspace)),
    );
    final roles = _eInvoiceRoles(ref);
    final gateway = await _probeEInvoiceGateway(ref);
    if (!context.mounted) return;
    stopUnlessShown(ref, invoice.workspaceId);
    final run = _EInvoiceExportRun(context, ref, subject);
    final export = await run.ask(
      reference: reference,
      route: route,
      gateway: gateway,
      roles: roles,
    );
    if (export == null || !context.mounted) return;
    if (export == EInvoiceExport.fixIdentity) {
      unawaited(context.push(Routes.legalIdentity));
      return;
    }
    if (export == EInvoiceExport.send || export == EInvoiceExport.sendCustomer) {
      // #4120 — an invoice issued before its values were kept with it is
      // sent with today's: each is named, and the person confirms first.
      if (!await confirmTodayValues(context, basis)) return;
      await run.send(
        gateway: gateway,
        toCustomer: export == EInvoiceExport.sendCustomer,
      );
      return;
    }
    if (export == EInvoiceExport.facturXDownload ||
        export == EInvoiceExport.facturXShare) {
      await run.facturX(share: export == EInvoiceExport.facturXShare);
      return;
    }
    await run.ublXml(share: export == EInvoiceExport.share);
    });


/// One invoice on its way out as an e-invoice: the parties it names (its
/// own snapshot), the LIVE seller identity, and the workspace's IBAN.
typedef _EInvoiceSubject = ({
  Invoice invoice,
  InvoiceParty seller,
  InvoiceParty buyer,
  InvoiceParty liveSeller,
  String iban,
});

/// Who may fix the identity (the owner) and who may send
/// (`Member.maySendEInvoices`, the send function's own rule).
({bool owner, bool issuer}) _eInvoiceRoles(WidgetRef ref) {
  final me = ref.read(myMemberProvider).value;
  return (
    owner: me?.actsAsOwner ?? false,
    issuer: me?.maySendEInvoices(ref.read(myPermissionsProvider)) ?? false,
  );
}


/// AWAITS the probe: a cached `.value` is null on the first open, which
/// would hide the Send button exactly when it is most wanted. A failed
/// probe reads as "not configured".
/// #4120 — what of the sending would be today's. A read that fails names
/// both values as today's: they are, and the person is told before Send.
Future<EInvoiceSendBasis> _sendBasis(WidgetRef ref, String invoiceId) async {
  try {
    return await ref.read(eInvoiceTransmissionsProvider).fetchSendBasis(invoiceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'e-invoice send basis failed', error: e, stackTrace: st);
    return const EInvoiceSendBasis(paymentToday: true, referenceToday: true);
  }
}

Future<EInvoiceGatewayConfig> _probeEInvoiceGateway(WidgetRef ref) async {
  try {
    return await ref.read(eInvoiceGatewayProvider.future);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'e-invoice gateway probe failed',
      error: e,
      stackTrace: st,
    );
    return EInvoiceGatewayConfig.notConfigured;
  }
}


/// The steps of one e-invoice export, over the invoice it sends and the
/// context and ref the export started from.
class _EInvoiceExportRun {
  _EInvoiceExportRun(this.context, this.ref, this.s);

  final BuildContext context;
  final WidgetRef ref;
  final _EInvoiceSubject s;

  /// The sheet: the route, the readiness verdict, what the configured
  /// channel still needs, and which legs this member may send on.
  Future<EInvoiceExport?> ask({
    required TaxReferenceSet reference,
    required EInvoiceRoute route,
    required EInvoiceGatewayConfig gateway,
    required ({bool owner, bool issuer}) roles,
  }) {
    final readiness = checkEInvoiceReadiness(
      invoice: s.invoice,
      seller: s.seller,
      buyer: s.buyer,
      // #922 — the sheet's default leg is the government platform; the
      // public-sector references are asked for there, as a warning.
      destination: 'government',
      account: installedInvoiceAccount(iban: s.iban),
      reference: reference,
    );
    // The same judgement against the LIVE identity: if that one passes, the
    // owner is not missing anything — the document is simply older than the
    // identity, and only a replacement can carry the new one.
    final identityFixedSince =
        s.invoice.sellerParty != null &&
        !readiness.ready &&
        checkEInvoiceReadiness(
          invoice: s.invoice,
          seller: s.liveSeller,
          buyer: s.buyer,
          account: installedInvoiceAccount(iban: s.iban),
          reference: reference,
        ).ready;
    // #2358 — what the configured channel receives, what it still needs,
    // and which official validator that format passes.
    final sendFormat = eInvoiceFormatFor(
      provider: gateway.provider.wire,
      destination: 'government',
      buyerEndpointScheme: s.buyer.endpointScheme,
    );
    // #4105 -- the same judgement the issue form makes before issuing.
    final sendGaps = channelGapsFor(gateway, seller: s.seller, buyer: s.buyer, iban: s.iban);
    // Only an `uncertain` submission stops Send (#3335): a prepared one is
    // claimed by the next send, and one in flight answers "in progress" until
    // its window passes and the server marks it uncertain — hiding those
    // would strand an invoice whose function died.
    final unsettled =
        ref.read(invoiceTransmissionsProvider).value?[s.invoice.id]?.status ==
        EInvoiceSubmissionStatus.uncertain;
    return showEInvoiceSheet(
      context,
      route: route,
      readiness: readiness,
      validator: eInvoiceValidators[
              gateway.configured ? sendFormat : EInvoiceFormat.en16931Ubl] ??
          '',
      sendChannel: route.businessChannel,
      sendGaps: sendGaps,
      mandates: mandateWarnings(
        s.seller.country,
        ref.read(clockProvider).now(),
        reference: reference,
      ),
      today: ref.read(clockProvider).now(),
      canFixIdentity: roles.owner,
      identityFixedSince: identityFixedSince,
      // Only an issuer sends, and only when a platform is configured — and
      // not while an earlier submission's outcome is unknown (#3335), nor
      // for a voided invoice (#3903): the server would refuse it anyway, so
      // the button is not offered.
      canSend:
          gateway.configured &&
          roles.issuer &&
          sendGaps.isEmpty &&
          !unsettled &&
          !s.invoice.isVoided,
      // The customer leg (#568): its own endpoint, its own flag, the same
      // issuer gate.
      canSendCustomer:
          gateway.customerConfigured &&
          roles.issuer &&
          !unsettled &&
          !s.invoice.isVoided &&
          ref
              .read(enabledFeaturesSyncProvider)
              .contains(WorkspaceFeature.einvoiceCustomerDelivery),
    );
  }

  /// Posts the document to the government platform or the customer leg.
  /// Dev mode + a configured test platform → choose the target (#393);
  /// anyone else goes straight to production, no extra tap. The picker
  /// judges the DESTINATION's environments (#568).
  Future<void> send({
    required EInvoiceGatewayConfig gateway,
    required bool toCustomer,
  }) async {
    final envGateway = toCustomer
        ? EInvoiceGatewayConfig(
            configured: true,
            environments:
                gateway.destinations['customer']?.environments ?? const {},
          )
        : gateway;
    final environment = await pickEInvoiceEnvironment(
      context,
      ref,
      gateway: envGateway,
    );
    if (environment == null || !context.mounted) return;
    await sendEInvoice(
      context,
      ref,
      s.invoice,
      seller: s.seller,
      buyer: s.buyer,
      iban: s.iban,
      environment: environment,
      destination: toCustomer ? 'customer' : 'government',
      provider: gateway.provider.wire,
    );
  }

  /// The hybrid Factur-X PDF (the XML inside) to the share sheet or
  /// Downloads.
  Future<void> facturX({required bool share}) => runGuarded(
    context,
    domain: 'money',
    message: 'factur-x export failed',
    errorText: context.l10n.workspaceGenericError,
    action: () async {
      stopUnlessShown(ref, s.invoice.workspaceId);
      // #3853 — the stored original, the same bytes as everywhere
      final file = await InvoiceDocumentFlow(context, ref).facturXFile(s.invoice, seller: s.seller, buyer: s.buyer, iban: s.iban);
      if (file.fileName.isEmpty) return;
      stopUnlessShown(ref, s.invoice.workspaceId);
      final bytes = Uint8List.fromList(file.bytes);
      if (share) {
        await ref.read(fileSharerProvider)(
          bytes: bytes,
          fileName: file.fileName,
          mimeType: 'application/pdf',
        );
        return;
      }
      if (!context.mounted) return;
      await savePdfToDownloads(context, ref, bytes: bytes, fileName: file.fileName);
    },
  );

  /// The UBL 2.1 XML to the share sheet or Downloads.
  Future<void> ublXml({required bool share}) {
    final association = ref.read(sellerIsAssociationProvider);
    final l10n = context.l10n;
    final locale = invoiceDocumentLocale(ref, s.invoice); // #3850
    return runGuarded(
      context,
      domain: 'money',
      message: 'e-invoice export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        stopUnlessShown(ref, s.invoice.workspaceId);
        // read before the archive a credit note cites is awaited (#4558)
        final reference = requireWorkspaceTaxReference(ref);
        final archive = ref.read(invoicesProvider.future)..ignore();
        final words = await documentStringsOf(locale);
        final preceding = await precedingInvoiceForSend(s.invoice, () => archive);
        stopUnlessShown(ref, s.invoice.workspaceId);
        final xml = buildInvoiceUbl(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, 
          preceding: preceding,
          creditedLineNote: words.creditedLine,
          invoice: s.invoice,
          seller: s.seller,
          buyer: s.buyer,
          iban: s.iban,
          lineText: (line) => invoiceLineTextFor(words, s.invoice, line,
              liveAssociation: association),
          reference: reference,
        ));
        final bytes = Uint8List.fromList(utf8.encode(xml));
        final fileName = '${safeFileSlug(s.invoice.number)}.xml';
        if (share) {
          await ref.read(fileSharerProvider)(
            bytes: bytes,
            fileName: fileName,
            mimeType: 'application/xml',
          );
          return;
        }
        if (!context.mounted) return;
        await savePdfToDownloads(context, ref, bytes: bytes, fileName: fileName);
      },
    );
  }
}
