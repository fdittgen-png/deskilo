// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the invoice book of the workspace: the archive, its template and images, the dunning and billing rules, the holds, matches and reminders, and the e-invoicing gateway and transmissions.
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/settings/settings.dart';
import '../../../core/state/policy_read.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/billing_rules.dart' show BillingRules;
import '../domain/dunning.dart';
import '../domain/einvoice_gateway.dart';
import '../domain/einvoice_transmissions.dart' show EInvoiceTransmissions;
import '../domain/invoice_pdf_template.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

part 'invoice_book_providers.g.dart';

/// The invoice archive (0060): RLS scopes rows — members their own,
/// admins the whole workspace.
@Riverpod(keepAlive: true)
Future<List<Invoice>> invoices(Ref ref) async {
  final queries = ref.watch(invoiceQueriesProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return queries.fetchInvoices(workspaceId);
}

/// Invoice-PDF template of the active workspace (#454); empty while no
/// workspace is selected. The renderer additionally gates on the
/// invoicePdfTemplate feature flag at the call site.
@Riverpod(keepAlive: true, retry: noPolicyRetry)
Future<InvoicePdfTemplate> invoicePdfTemplate(Ref ref) async {
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return InvoicePdfTemplate.empty;
  return ref
      .watch(reportTemplateRepositoryProvider)
      .fetchInvoicePdfTemplate(workspaceId);
}

/// The workspace's report-image library (#488) — the names templates
/// can reference with `![name]`.
@riverpod
Future<List<String>> reportImages(Ref ref) async {
  final repository = ref.watch(reportTemplateRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.listReportImages(workspaceId);
}

/// One library image's bytes, cached per name (#488).
@Riverpod(keepAlive: true)
Future<Uint8List?> reportImageBytes(Ref ref, String name) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return null;
  return ref
      .read(reportTemplateRepositoryProvider)
      .fetchReportImage(workspaceId, name);
}

/// Dunning policy of the active workspace (#472); defaults while none
/// is stored. The Open tab derives reminder suggestions from it.
@Riverpod(keepAlive: true, retry: noPolicyRetry)
Future<DunningRules> dunningRules(Ref ref) async {
  // #2484 — the first reminder's delay is a SETTING (the workspace's
  // snapshot); without one (server and bundled registry both unreachable)
  // the rules keep the registry's own default.
  final settings = ref
      .watch(currentSettingsProvider.future)
      .then<SettingsSet?>(
        (s) => s,
        onError: (Object e, StackTrace st) {
          TraceLogger.instance.warn(
            'settings',
            'dunning delay from the registry default',
            error: e,
            stackTrace: st,
          );
          return null;
        },
      );
  final workspaceId = await currentWorkspaceRowId(ref);
  // #3742 — no workspace, no business whose rules these would replace.
  if (workspaceId == null) return DunningRules.defaults;
  final rules = await ref
      .watch(dunningRepositoryProvider)
      .fetchDunningRules(workspaceId);
  return rules.withSettings(await settings);
}

/// #802 — when the two automatic invoice runs happen; defaults while
/// nothing is stored, which is what every workspace starts with.
@Riverpod(keepAlive: true, retry: noPolicyRetry)
Future<BillingRules> billingRules(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(billingRulesRepositoryProvider);
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return BillingRules.defaults;
  return repository.fetchBillingRules(workspaceId);
}

/// #1913 — invoiceId → reason of its active dunning hold.
@Riverpod(keepAlive: true)
Future<Map<String, String>> dunningHolds(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref.read(dunningRepositoryProvider).fetchDunningHolds(workspaceId);
}

/// invoiceId → its payment match (0067) — the invoice lifecycle state.
@Riverpod(keepAlive: true)
Future<Map<String, InvoiceMatch>> invoiceMatches(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref.read(invoiceQueriesProvider).fetchInvoiceMatches(workspaceId);
}

/// The parts in which each credit note was given back, by credit note.
@Riverpod(keepAlive: true)
Future<Map<String, List<CreditNoteRefund>>> creditNoteRefunds(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref.read(invoiceQueriesProvider).fetchCreditNoteRefunds(workspaceId);
}

/// invoiceId → reminder count + last instant (0066), for the archive
/// badges.
@Riverpod(keepAlive: true)
Future<Map<String, ({int count, DateTime last})>> invoiceReminders(
  Ref ref,
) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref.read(invoiceQueriesProvider).fetchInvoiceReminders(workspaceId);
}

/// Whether this workspace can SEND an e-invoice (0073) — the affordance
/// only shows when the owner has configured a platform and the function is
/// deployed. The function is not asked where the database says that no
/// platform is stored: sending is off then, and it could only say the same.
@Riverpod(keepAlive: true)
Future<EInvoiceGatewayConfig> eInvoiceGateway(Ref ref) async {
  final transmissions = ref.watch(eInvoiceTransmissionsProvider);
  // Read, not watched: a right that arrives later is no reason to ask again.
  final readsStatus = ref.read(myPermissionsProvider).contains(WorkspacePermission.manageIntegrations);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null || (readsStatus && await _sendingIsOff(transmissions, workspaceId))) {
    return EInvoiceGatewayConfig.notConfigured;
  }
  return transmissions.fetchEInvoiceGateway(workspaceId);
}

/// Whether the database says that [workspaceId] stored no platform. Asked only for whoever may set it up, whom alone it
/// answers. An answer that fails is no "off": the function is asked then.
Future<bool> _sendingIsOff(EInvoiceTransmissions transmissions, String workspaceId) async {
  try {
    return !(await transmissions.fetchEInvoiceStatus(workspaceId)).configured;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'whether sending e-invoices is on was not read', error: e, stackTrace: st);
    return false;
  }
}

/// The owner-visible state of the platform credentials (0071): non-secret
/// fields plus the NAMES of the secrets that are set.
@riverpod
Future<EInvoiceProviderStatus> eInvoiceStatus(Ref ref) async {
  final transmissions = ref.watch(eInvoiceTransmissionsProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) {
    return const EInvoiceProviderStatus(configured: false);
  }
  return transmissions.fetchEInvoiceStatus(workspaceId);
}

/// invoiceId → its latest transmission (0071), for the detail sheet's
/// "sent on / accepted by" line.
@Riverpod(keepAlive: true)
Future<Map<String, InvoiceTransmission>> invoiceTransmissions(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref
      .read(eInvoiceTransmissionsProvider)
      .fetchInvoiceTransmissions(workspaceId);
}
