// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/save_vat_filing_file.dart';
import '../application/vat_register_files.dart';
import '../domain/accounting_view.dart';
import '../domain/vat_filing_files.dart';
import '../domain/vat_return_documents.dart';
import 'money_providers.dart';
import 'till_sales_left_out_providers.dart';

export 'vat_filing_profile_providers.dart' show vatFilerSourcesProvider;

part 'vat_declaration_providers.g.dart';

/// The workspace's VAT declarations (0107), newest period first. Own
/// file so money_providers.dart stays at its file_length snapshot.
@riverpod
Future<List<VatDeclaration>> vatDeclarations(Ref ref) async {
  final repository = ref.watch(taxReportingRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchVatDeclarations(workspaceId);
}

/// The VAT regime of the business that is open, '' while none is. Call it before the first await of a provider.
Future<String> vatRegimeOfBusiness(Ref ref) {
  final business = ref.watch(currentWorkspaceProvider.future);
  return business.then((w) => w?.vatRegime ?? '');
}

/// Reading the business again from a page.
extension BusinessReadAgain on WidgetRef {
  /// Reads the business's own details and its taxes again: its country and its postal code decide the VAT of goods too.
  void readBusinessAgain() => this
    ..invalidate(myWorkspacesProvider)
    ..invalidate(businessTaxesProvider);
}

/// The tax reference of the open business, waited for: null while no business is open.
final businessTaxesProvider = FutureProvider.autoDispose<TaxReferenceSet?>(
  name: 'businessTaxesProvider',
  (ref) async => (await ref.watch(workspaceContextProvider.future))?.taxReference.set,
  retry: (_, _) => null, // the context it reads is asked again by itself
);

/// #2357 — saving the filing file of a return, for the space as it is.
@riverpod
SaveVatFilingFile saveVatFilingFile(Ref ref) {
  final w = ref.watch(currentWorkspaceProvider).value;
  final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
  final clock = ref.watch(clockProvider);
  return SaveVatFilingFile(
    ref.watch(fileSaverProvider),
    clock.now,
    reference: reference,
    // No party until the workspace's own tax reference is ready: the basis
    // the file is stated on comes from it.
    party: w == null || reference == null
        ? null
        : VatFilingParty(
            countryCode: w.countryCode,
            name: w.name,
            street: w.street,
            postalCode: w.postalCode,
            city: w.city,
            vatId: w.vatId,
            legalId: w.legalId,
            onReceipts: taxPointBasisOf(
              InvoiceLegal.fromJson(w.invoiceLegal),
              w.countryCode,
              reference: reference,
            ).onReceipts,
          ),
  );
}

/// The function that sells at a till, by its name on the server.
const String _tillKey = 'counterReceipts';

/// The till for the registers. Null for a space that never switched one on, since nothing is asked for it that could fail. A
/// till that is switched off is told as such: what it sold before still belongs into the registers.
VatRegisterTill? _registerTill(Ref ref) {
  final reader = ref.watch(tillVatDaysReaderProvider);
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (reader == null || workspace == null) return null;
  // features not known yet are no space without a till
  final inUse = featureOn(ref.watch(enabledFeatureKeysProvider), _tillKey, byDefault: true);
  if (!inUse && !workspace.featureFlags.containsKey(_tillKey)) return null;
  return (
    workspaceId: workspace.id,
    read: (from, to) => reader.issued((workspaceId: workspace.id, from: from, to: to)),
    inUse: inUse,
  );
}

/// The registers and the annual summary of a Spanish or an Italian space,
/// read from the issued documents and the returns when a file is asked for.
@riverpod
VatRegisterFiles vatRegisterFiles(Ref ref) => VatRegisterFiles(
  party: ref.watch(saveVatFilingFileProvider).party,
  invoices: () => ref.read(invoicesProvider.future),
  declarations: () => ref.read(vatDeclarationsProvider.future),
  taxPoints: () => ref.read(vatTaxPointsTodayProvider.future),
  till: _registerTill(ref),
  reference: ref.watch(readyWorkspaceContextProvider)?.taxReference.set,
  monthly: switch (ref.watch(currentWorkspaceProvider).value) {
    final w? =>
      InvoiceLegal.fromJson(w.invoiceLegal).filingPeriod ==
          VatDeclarationPeriod.month,
    null => false,
  },
);

/// #3616 — the period's tax points read again from the issued invoices,
/// on the space's basis and with the payments the return used (the same
/// engine as the VAT report): what a return's boxes are compared with.
/// Every invoice's points; a return keeps the ones of its period. The space's
/// rules follow the space, so it is held until both are there.
@visibleForTesting
final vatTaxPointsTodayProvider =
    FutureProvider.autoDispose<List<VatTaxPointAmount>>((ref) => readToEnd(ref, () async {
      final workspace = await ref.watch(currentWorkspaceProvider.future);
      final context = ref.watch(readyWorkspaceContextProvider);
      if (workspace == null || context == null) return const [];
      final reference = context.taxReference.set;
      final invoices = await ref.watch(invoicesProvider.future);
      final matches = await ref.watch(invoiceMatchesProvider.future);
      final view = accountingView(invoices, matches);
      final instalments = await ref
          .read(invoiceQueriesProvider)
          .fetchInvoiceInstalments(workspace.id);
      return vatTaxPointLedger(
        view.invoices,
        matches: matchesWithRefunds(view.matches, await ref.watch(creditNoteRefundsProvider.future)),
        instalments: accountingInstalments(invoices, matches, instalments),
        basis: taxPointBasisOf(
          InvoiceLegal.fromJson(workspace.invoiceLegal),
          workspace.countryCode,
          reference: reference,
        ).forReturnOf(workspace.countryCode),
        reference: reference,
        dayOf: context.calendar.dateOf,
      );
    }), name: 'vatTaxPointsTodayProvider');

/// Whether the person is an active owner, alone or with others: only they change what the next return corrects.
final ownsBusinessProvider = Provider.autoDispose<bool>((ref) {
  final me = ref.watch(myMemberProvider).settled;
  return me != null && me.actsAsOwner;
});

/// #3616 — the return [declarationId] with the documents behind each of its
/// boxes; null while it is not found among the space's returns. Its documents
/// are asked for only once it is found, so it is held until then.
final vatReturnBoxesProvider = FutureProvider.autoDispose
    .family<({VatDeclaration declaration, List<VatBoxDocuments> boxes})?, String>(
      (ref, declarationId) => readToEnd(ref, () async {
        final declarations = await ref.watch(vatDeclarationsProvider.future);
        final declaration = declarations
            .where((d) => d.id == declarationId)
            .firstOrNull;
        final workspace = await ref.watch(currentWorkspaceProvider.future);
        final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
        if (declaration == null || workspace == null || reference == null) {
          return null;
        }
        return (
          declaration: declaration,
          boxes: vatBoxDocuments(
            declaration,
            await ref.watch(vatTaxPointsTodayProvider.future),
            country: workspace.countryCode,
            reference: reference,
          ),
        );
      }),
      name: 'vatReturnBoxesProvider',
    );
