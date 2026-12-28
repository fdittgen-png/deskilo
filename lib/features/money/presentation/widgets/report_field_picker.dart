// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_placeholder.dart';

/// #822 — the data fields as a searchable, GROUPED picker: the chips
/// under the active element stay for the quick reach, this is the
/// place to find a field by name when there are thirty-odd of them.
/// Pops with the markup to insert (`{{ field }}`, or a loop scaffold
/// for `lines` / `vat`), or null.
Future<String?> showReportFieldPicker(
  BuildContext context, {
  /// #880 — the owner's text keys, offered as `text.<key>`.
  List<String> textKeys = const [],
}) =>
    showTask<String>(
      context,
      size: TaskSize.standard,
      builder: (_) => _FieldPickerSheet(textKeys: textKeys),
    );

/// The group [field] is shown under: an owner's own `text.<key>` under their
/// texts, a registry field under its topic, any other name under the legal
/// mentions.
@visibleForTesting
ReportFieldGroup reportFieldGroup(String field) => field.startsWith('text.')
    ? ReportFieldGroup.texts
    : ReportPlaceholder.of(field)?.group ?? ReportFieldGroup.legal;

/// #966 — what a field IS, in one line, in the reader's language. Every
/// registry placeholder has one (pinned by test); an unknown field (a
/// text key) reads as itself.
@visibleForTesting
String reportFieldMeaning(String field, AppLocalizations l10n) {
  final placeholder = ReportPlaceholder.of(field);
  return placeholder == null ? field : _meanings[placeholder]?.call(l10n) ?? field;
}

@visibleForTesting
String reportFieldGroupName(ReportFieldGroup group, AppLocalizations l10n) =>
    switch (group) {
      ReportFieldGroup.document =>
        l10n.reportFieldGroupDocument,
      ReportFieldGroup.member =>
        l10n.reportFieldGroupMember,
      ReportFieldGroup.money => l10n.reportFieldGroupMoney,
      ReportFieldGroup.legal =>
        l10n.reportFieldGroupLegal,
      ReportFieldGroup.loops =>
        l10n.reportFieldGroupLoops,
      ReportFieldGroup.texts => l10n.reportFieldGroupTexts,
      ReportFieldGroup.seller => l10n.reportFieldGroupSeller,
      ReportFieldGroup.bank => l10n.reportFieldGroupBank,
      ReportFieldGroup.usage => l10n.reportFieldGroupUsage,
      ReportFieldGroup.vat => l10n.reportFieldGroupVat,
      ReportFieldGroup.sites => l10n.featureMultiSite,
      ReportFieldGroup.status =>
        l10n.reportFieldGroupStatus,
    };

final _meanings = <ReportPlaceholder, String Function(AppLocalizations)>{
  ReportPlaceholder.number: (l) => l.reportFieldMeaningNumber,
  ReportPlaceholder.member: (l) => l.reportFieldMeaningMember,
  ReportPlaceholder.workspace: (l) => l.reportFieldMeaningWorkspace,
  ReportPlaceholder.workspaceAddress: (l) => l.reportFieldMeaningWorkspaceAddress,
  ReportPlaceholder.period: (l) => l.reportFieldMeaningPeriod,
  ReportPlaceholder.periodMonth: (l) => l.reportFieldMeaningPeriodMonth,
  ReportPlaceholder.periodYear: (l) => l.reportFieldMeaningPeriodYear,
  ReportPlaceholder.issued: (l) => l.reportFieldMeaningIssued,
  ReportPlaceholder.dueDate: (l) => l.reportFieldMeaningDueDate,
  ReportPlaceholder.purchaseOrder: (l) => l.reportFieldMeaningPurchaseOrder,
  ReportPlaceholder.buyerReference: (l) => l.reportFieldMeaningBuyerReference,
  ReportPlaceholder.issuedBy: (l) => l.reportFieldMeaningIssuedBy,
  ReportPlaceholder.replaces: (l) => l.reportFieldMeaningReplaces,
  ReportPlaceholder.total: (l) => l.reportFieldMeaningTotal,
  ReportPlaceholder.charges: (l) => l.reportFieldMeaningCharges,
  ReportPlaceholder.payments: (l) => l.reportFieldMeaningPayments,
  ReportPlaceholder.voided: (l) => l.reportFieldMeaningVoided,
  ReportPlaceholder.proforma: (l) => l.reportFieldMeaningProforma,
  ReportPlaceholder.copy: (l) => l.reportFieldMeaningCopy,
  ReportPlaceholder.hasVat: (l) => l.reportFieldMeaningHasVat,
  ReportPlaceholder.lines: (l) => l.reportFieldMeaningLines,
  ReportPlaceholder.vat: (l) => l.reportFieldMeaningVat,
  ReportPlaceholder.netTotal: (l) => l.reportFieldMeaningNetTotal,
  ReportPlaceholder.vatTotal: (l) => l.reportFieldMeaningVatTotal,
  ReportPlaceholder.creditNote: (l) => l.reportFieldMeaningCreditNote,
  ReportPlaceholder.depositInvoice: (l) => l.reportFieldMeaningDepositInvoice,
  ReportPlaceholder.finalInvoice: (l) => l.reportFieldMeaningFinalInvoice,
  ReportPlaceholder.deliveryTerm: (l) => l.reportFieldMeaningDeliveryTerm,
  ReportPlaceholder.documentTitle: (l) => l.reportFieldMeaningDocumentTitle,
  ReportPlaceholder.termsFrom: (l) => l.reportFieldMeaningTermsFrom,
  ReportPlaceholder.priceBasis: (l) => l.reportFieldMeaningPriceBasis,
  ReportPlaceholder.termsDiscount: (l) => l.reportFieldMeaningTermsDiscount,
  ReportPlaceholder.nextTerms: (l) => l.reportFieldMeaningNextTerms,
  ReportPlaceholder.monthlyPrices: (l) => l.reportFieldMeaningMonthlyPrices,
  ReportPlaceholder.usePrices: (l) => l.reportFieldMeaningUsePrices,
  ReportPlaceholder.includedItems: (l) => l.reportFieldMeaningIncludedItems,
  ReportPlaceholder.refundTotal: (l) => l.reportFieldMeaningRefundTotal,
  ReportPlaceholder.paidSoFar: (l) => l.reportFieldMeaningPaidSoFar,
  ReportPlaceholder.credited: (l) => l.reportFieldMeaningCredited,
  ReportPlaceholder.remainingToPay: (l) => l.reportFieldMeaningRemainingToPay,
  ReportPlaceholder.iban: (l) => l.reportFieldMeaningIban,
  ReportPlaceholder.bic: (l) => l.reportFieldMeaningBic,
  ReportPlaceholder.bankName: (l) => l.reportFieldMeaningBankName,
  ReportPlaceholder.bankAccount: (l) => l.reportFieldMeaningBankAccount,
  ReportPlaceholder.bankCode: (l) => l.reportFieldMeaningBankCode,
  ReportPlaceholder.accountHolder: (l) => l.reportFieldMeaningAccountHolder,
  ReportPlaceholder.paymentReference: (l) => l.reportFieldMeaningPaymentReference,
  ReportPlaceholder.invoiceReference: (l) => l.reportFieldMeaningInvoiceReference,
  ReportPlaceholder.taxRules: (l) => l.reportFieldMeaningTaxRules,
  ReportPlaceholder.sellerLegalForm: (l) => l.reportFieldMeaningSellerLegalForm,
  ReportPlaceholder.sellerRegistration: (l) => l.reportFieldMeaningSellerRegistration,
  ReportPlaceholder.sellerVatId: (l) => l.reportFieldMeaningSellerVatId,
  ReportPlaceholder.sellerLegalId: (l) => l.reportFieldMeaningSellerLegalId,
  ReportPlaceholder.exemptionReason: (l) => l.reportFieldMeaningExemptionReason,
  ReportPlaceholder.vatExigibilityMention: (l) => l.reportFieldMeaningVatExigibilityMention,
  ReportPlaceholder.clientName: (l) => l.reportFieldMeaningClientName,
  ReportPlaceholder.clientCompany: (l) => l.reportFieldMeaningClientCompany,
  ReportPlaceholder.clientPhone: (l) => l.reportFieldMeaningClientPhone,
  ReportPlaceholder.clientEmail: (l) => l.reportFieldMeaningClientEmail,
  ReportPlaceholder.clientAddress: (l) => l.reportFieldMeaningClientAddress,
  ReportPlaceholder.clientVatId: (l) => l.reportFieldMeaningClientVatId,
  ReportPlaceholder.clientLegalId: (l) => l.reportFieldMeaningClientLegalId,
  ReportPlaceholder.clientMemberNumber: (l) => l.reportFieldMeaningClientMemberNumber,
  ReportPlaceholder.usagePaid: (l) => l.reportFieldMeaningUsagePaid,
  ReportPlaceholder.usageIncludedHalfDays: (l) => l.reportFieldMeaningUsageIncludedHalfDays,
  ReportPlaceholder.usageUsedHalfDays: (l) => l.reportFieldMeaningUsageUsedHalfDays,
  ReportPlaceholder.usageRemainingHalfDays: (l) => l.reportFieldMeaningUsageRemainingHalfDays,
  ReportPlaceholder.usageExtraHalfDays: (l) => l.reportFieldMeaningUsageExtraHalfDays,
  ReportPlaceholder.usageOverage: (l) => l.reportFieldMeaningUsageOverage,
  ReportPlaceholder.usageSupplements: (l) => l.reportFieldMeaningUsageSupplements,
  ReportPlaceholder.usageRecords: (l) => l.reportFieldMeaningUsageRecords,
  ReportPlaceholder.vatPeriod: (l) => l.reportFieldMeaningVatPeriod,
  ReportPlaceholder.vatPeriodNet: (l) => l.reportFieldMeaningVatPeriodNet,
  ReportPlaceholder.vatPeriodVat: (l) => l.reportFieldMeaningVatPeriodVat,
  ReportPlaceholder.vatPeriodGross: (l) => l.reportFieldMeaningVatPeriodGross,
  ReportPlaceholder.vatBasisNote: (l) => l.reportFieldMeaningVatBasisNote,
  ReportPlaceholder.siteName: (l) => l.reportFieldMeaningSiteName,
  ReportPlaceholder.siteAddress: (l) => l.reportFieldMeaningSiteAddress,
  ReportPlaceholder.usageSites: (l) => l.reportFieldMeaningUsageSites,
  ReportPlaceholder.pendingPaymentsTotal: (l) => l.reportFieldMeaningPendingPaymentsTotal,
  ReportPlaceholder.pendingExpensesTotal: (l) => l.reportFieldMeaningPendingExpensesTotal,
  ReportPlaceholder.statusFrom: (l) => l.reportFieldMeaningStatusFrom,
  ReportPlaceholder.statusTo: (l) => l.reportFieldMeaningStatusTo,
  ReportPlaceholder.statusInvoiced: (l) => l.reportFieldMeaningStatusInvoiced,
  ReportPlaceholder.statusCreditNotes: (l) => l.reportFieldMeaningStatusCreditNotes,
  ReportPlaceholder.statusPayments: (l) => l.reportFieldMeaningStatusPayments,
  ReportPlaceholder.statusReimbursed: (l) => l.reportFieldMeaningStatusReimbursed,
  ReportPlaceholder.statusRepartitioned: (l) => l.reportFieldMeaningStatusRepartitioned,
  ReportPlaceholder.statusCredits: (l) => l.reportFieldMeaningStatusCredits,
  ReportPlaceholder.statusNet: (l) => l.reportFieldMeaningStatusNet,
  ReportPlaceholder.statusMembers: (l) => l.reportFieldMeaningStatusMembers,
  ReportPlaceholder.declarationStatus: (l) => l.vatDeclStatus,
  ReportPlaceholder.declarationNote: (l) => l.reportFieldMeaningDeclarationNote,
  ReportPlaceholder.declarationInvoiceCount: (l) => l.featureInvoicing,
  ReportPlaceholder.configurationRows: (l) => l.workspaceConfigPdfTitle,
  ReportPlaceholder.vatFormBoxes: (l) => l.vatDeclBoxes,
  ReportPlaceholder.vatPositions: (l) => l.reportFieldMeaningVatPositions,
  ReportPlaceholder.vatRateTotals: (l) => l.reportFieldMeaningVatRateTotals,
  ReportPlaceholder.paymentTerms: (l) => l.reportFieldMeaningPaymentTerms,
  ReportPlaceholder.paymentTermsSource: (l) => l.reportFieldMeaningPaymentTermsSource,
  ReportPlaceholder.latePenalty: (l) => l.reportFieldMeaningLatePenalty,
  ReportPlaceholder.recoveryIndemnity: (l) => l.reportFieldMeaningRecoveryIndemnity,
  ReportPlaceholder.escompte: (l) => l.reportFieldMeaningEscompte,
  ReportPlaceholder.insurance: (l) => l.reportFieldMeaningInsurance,
  ReportPlaceholder.specialMentions: (l) => l.reportFieldMeaningSpecialMentions,
  ReportPlaceholder.currency: (l) => l.reportFieldMeaningCurrency,
  ReportPlaceholder.bookPeriod: (l) => l.reportFieldMeaningBookPeriod,
  ReportPlaceholder.bookRows: (l) => l.reportFieldMeaningBookRows,
  ReportPlaceholder.bookTotalDebit: (l) => l.reportFieldMeaningBookTotalDebit,
  ReportPlaceholder.bookTotalCredit: (l) => l.reportFieldMeaningBookTotalCredit,
  ReportPlaceholder.receiptTitle: (l) => l.reportFieldMeaningReceiptTitle,
  ReportPlaceholder.receiptTaxLabel: (l) => l.reportFieldMeaningReceiptTaxLabel,
  ReportPlaceholder.receiptTax: (l) => l.reportFieldMeaningReceiptTax,
  ReportPlaceholder.receiptTotalLabel: (l) => l.reportFieldMeaningReceiptTotalLabel,
  ReportPlaceholder.receiptTenders: (l) => l.reportFieldMeaningReceiptTenders,
  ReportPlaceholder.receiptChangeLabel: (l) => l.reportFieldMeaningReceiptChangeLabel,
  ReportPlaceholder.receiptChange: (l) => l.reportFieldMeaningReceiptChange,
  ReportPlaceholder.receiptCopy: (l) => l.reportFieldMeaningReceiptCopy,
  ReportPlaceholder.receiptFooter: (l) => l.reportFieldMeaningReceiptFooter,
  ReportPlaceholder.receiptNote: (l) => l.reportFieldMeaningReceiptNote,
  ReportPlaceholder.receiptCustomer: (l) => l.reportFieldMeaningReceiptCustomer,
  ReportPlaceholder.receiptSeller: (l) => l.reportFieldMeaningReceiptSeller,
  ReportPlaceholder.receiptTaxSplit: (l) => l.reportFieldMeaningReceiptTaxSplit,
  ReportPlaceholder.entitlement: (l) => l.reportFieldMeaningEntitlement,
  ReportPlaceholder.services: (l) => l.reportFieldMeaningServices,
  ReportPlaceholder.servicesTotal: (l) => l.reportFieldMeaningServicesTotal,
  ReportPlaceholder.packages: (l) => l.reportFieldMeaningPackages,
  ReportPlaceholder.openPositions: (l) => l.reportFieldMeaningOpenPositions,
  ReportPlaceholder.paymentsCredits: (l) => l.reportFieldMeaningPaymentsCredits,
  ReportPlaceholder.invoicedSeparately: (l) => l.reportFieldMeaningInvoicedSeparately,
  ReportPlaceholder.balanceState: (l) => l.reportFieldMeaningBalanceState,
  ReportPlaceholder.balanceAmount: (l) => l.reportFieldMeaningBalanceAmount,
  ReportPlaceholder.balanceNote: (l) => l.reportFieldMeaningBalanceNote,
};

/// What a field inserts: a token, or for a loop the scaffold that iterates
/// it — one table row per item, ready to edit.
@visibleForTesting
String reportFieldMarkup(String field) => _loopMarkup[ReportPlaceholder.of(field)] ?? '{{ $field }}';

/// The loop each list inserts. Every row ends with a line break before the loop does: without it the rows print as one.
/// A subscription row composes its own wording from the month and the
/// percentage; every other kind keeps its label.
const _loopMarkup = <ReportPlaceholder, String>{
  ReportPlaceholder.lines:
      '{% for line in lines %}{% if line.kind == "subscription" %}{{ line.month }} {{ line.pct }} %{% else %}{{ line.label }}{% endif %} | {{ line.amount }}\n{% endfor %}',
  ReportPlaceholder.vat:
      '{% for v in vat %}{{ v.rate }} | {{ v.net }} | {{ v.amount }}\n{% endfor %}',
  ReportPlaceholder.usageRecords:
      '{% for r in usage_records %}{{ r.date }} | {{ r.space }} | {{ r.counted }}\n{% endfor %}',
  ReportPlaceholder.configurationRows:
      '{% for row in configuration_rows %}{{ row.label }} | {{ row.value }} | {{ row.detail }}\n{% endfor %}',
  ReportPlaceholder.vatFormBoxes:
      '{% for box in vat_form_boxes %}{{ box.code }} | {{ box.label }} | {{ box.net }} | {{ box.vat }}\n{% endfor %}',
  ReportPlaceholder.vatPositions:
      '{% for p in vat_positions %}{{ p.number }} | {{ p.rate }} | {{ p.net }} | {{ p.vat }} | {{ p.gross }}\n{% endfor %}',
  ReportPlaceholder.vatRateTotals:
      '{% for t in vat_rate_totals %}{{ t.rate }} | {{ t.net }} | {{ t.vat }} | {{ t.gross }}\n{% endfor %}',
  ReportPlaceholder.bookRows:
      '{% for row in book_rows %}{{ row.label }} | {{ row.debit }} | {{ row.credit }} | {{ row.balance }}\n{% endfor %}',
  ReportPlaceholder.statusMembers:
      '{% for m in status_members %}{{ m.number }} {{ m.name }} | {{ m.invoiced }} / {{ m.paid }}\n{% endfor %}',
  ReportPlaceholder.receiptTenders:
      '{% for t in receipt_tenders %}{{ t.label }} | {{ t.amount }}\n{% endfor %}',
  ReportPlaceholder.taxRules:
      '{% for rule in tax_rules %}{{ rule.line }}\n{% endfor %}',
  ReportPlaceholder.receiptTaxSplit:
      '{% for t in receipt_tax_split %}{{ t.label }} | {{ t.amount }}\n{% endfor %}',
  ReportPlaceholder.monthlyPrices: '{% for row in monthly_prices %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.usePrices:
      '{% for row in use_prices %}{{ row.label }} ({{ row.when }}) | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.includedItems: '{% for row in included_items %}{{ row.label }}\n{% endfor %}',
  ReportPlaceholder.services: '{% for row in services %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.packages: '{% for row in packages %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.openPositions: '{% for row in open_positions %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.paymentsCredits: '{% for row in payments_credits %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
  ReportPlaceholder.invoicedSeparately:
      '{% for row in invoiced_separately %}{{ row.label }} | {{ row.amount }}\n{% endfor %}',
};

class _FieldPickerSheet extends StatefulWidget {
  const _FieldPickerSheet({this.textKeys = const []});

  final List<String> textKeys;

  @override
  State<_FieldPickerSheet> createState() => _FieldPickerSheetState();
}

class _FieldPickerSheetState extends State<_FieldPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final q = foldForSearch(_query.trim());
    final fields = [
      ...InvoicePdfTemplate.placeholders,
      for (final key in widget.textKeys) 'text.$key',
    ].where((f) =>
        q.isEmpty ||
        f.contains(q) ||
        foldForSearch(reportFieldMeaning(f, l10n)).contains(q)).toList();
    final groups = <ReportFieldGroup, List<String>>{};
    for (final f in fields) {
      groups.putIfAbsent(reportFieldGroup(f), () => []).add(f);
    }
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.reportDesignerFields,
                style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            AppSearchField(
              key: const ValueKey('report-fields-search'),
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              hint: l10n.reportDesignerFieldsSearch,
              dense: true,
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final group in ReportFieldGroup.values)
                    if (groups[group] case final list?) ...[
                      Padding(
                        padding: const EdgeInsets.only(
                            top: AppSpacing.sm, bottom: AppSpacing.xs),
                        child: Text(
                          reportFieldGroupName(group, l10n),
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                      // #966 — the field AND what it means, one row
                      // each: a name alone is a riddle.
                      for (final f in list)
                        ListTile(
                          key: ValueKey('report-field-$f'),
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding: EdgeInsets.zero,
                          title: Text(f,
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 12)),
                          subtitle: Text(reportFieldMeaning(f, l10n),
                              style: theme.textTheme.bodySmall),
                          onTap: () =>
                              Navigator.of(context).pop(reportFieldMarkup(f)),
                        ),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
